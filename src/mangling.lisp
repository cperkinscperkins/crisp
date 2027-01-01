;;; src/mangling.lisp
(in-package :crisp.compiler)

;;; =========================================================
;;; Centralized Name Mangling & Type Naming Logic
;;; =========================================================



(defvar *template-arity-lookup-fn* nil
        "A hook for looking up the arity of a template by name (symbol or string).
   Should be set by the templates module. Returns integer or nil.")

(defun split-string (string delimiter)
  "Splits a string by a character delimiter."
  (loop for i = 0 then (1+ j)
          as j = (position delimiter string :start i)
        collect (subseq string i j)
        while j))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- BUG 186: a templated struct over a soa-vector mangles and unmangles
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defvar *186-mangled-name-tokens* (make-hash-table :test 'equal)
  "BUG 186.  Mangled template-instance NAME (string) -> its token strings, base first, as
   mangle-template-struct-name built it.  A param that is a registered type (a def-struct such as
   MY_PT or the 101 shadow struct SAMPLE_ADJ) is ONE token even when its name contains #\\_.
   Never cleared: a mangled name's tokens do not depend on the compile that produced it.")

(defun %186-param-tokens (mangled-param)
  "BUG 186.  The token strings one already-mangled template param contributes to its parent's name.
   In order: a recorded mangled name -> its recorded tokens (so POINT_FLOAT still regroups to
   (POINT FLOAT) by arity); a registered type name (def-struct, alias) -> one whole token, even with
   #\\_ in it; anything else -> the old split on #\\_ (today's behaviour)."
  (cl:let* ((str (format nil "~a" mangled-param))
            (recorded (gethash str *186-mangled-name-tokens*)))
    (cl:cond
      (recorded recorded)
      ((not (find #\_ str)) (list str))
      ((and (symbolp mangled-param)
            (or (gethash mangled-param *crisp-types*)
                (gethash mangled-param *crisp-type-aliases*)))
       (log:debug "186: param ~s is a registered type -- one token" mangled-param)
       (list str))
      (t (split-string str #\_)))))

(defun mangle-template-struct-name (name params)
  "Generates the mangled name for a struct template instance. e.g. POINT (FLOAT) -> POINT_FLOAT
   BUG 186: also records the name's tokens in *186-mangled-name-tokens*, so the unmangler need not
   guess where a param with #\\_ in its name (MY_PT, SAMPLE_ADJ) begins and ends."
  (log:debug "mangle-template-struct-name: name=~s (type=~a) params=~s" name (type-of name) params)
  (unless name (return-from mangle-template-struct-name nil))
  (let ((mangled-params (mapcar (lambda (p)
                                     (if (consp p)
                                         (mangle-template-struct-name (first p) (rest p))
                                         p))
                               params)))
    (if mangled-params
        (common-lisp:let* ((pkg (common-lisp:symbol-package name))
                           (pkg-name (common-lisp:package-name pkg))
                           (mangled-str (common-lisp:format nil "~a_~{~a~^_~}" name mangled-params))
                           (tokens (cons (common-lisp:format nil "~a" name)
                                         (common-lisp:loop for mp in mangled-params
                                                           append (%186-param-tokens mp)))))
          ;; Record only when the tokens re-join to exactly the name (they always should).
          (common-lisp:if (common-lisp:string= (common-lisp:format nil "~{~a~^_~}" tokens) mangled-str)
                          (common-lisp:unless (common-lisp:equal (gethash mangled-str *186-mangled-name-tokens*) tokens)
                            (log:debug "186: record ~a -> ~s" mangled-str tokens)
                            (common-lisp:setf (gethash mangled-str *186-mangled-name-tokens*) tokens))
                          (log:warn "186: tokens ~s do not re-join to ~a -- not recorded" tokens mangled-str))
          ;; Avoid interning in locked packages (CL, KEYWORD) by name string
          (common-lisp:if (common-lisp:or (common-lisp:string= pkg-name "COMMON-LISP")
                            (common-lisp:string= pkg-name "KEYWORD"))
                          (common-lisp:intern mangled-str *package*)
                          (common-lisp:intern mangled-str pkg)))
        name)))

;;; The Helper Functions for Unmangling (from types.lisp)

;;;; ----------------------------------------------------------------------
;;;; Endeavour 202 -- derived types through handles
;;;; See tests/spec/202-derived-through-handles/derived-through-handles.md.
;;;; ----------------------------------------------------------------------

(defun %unmangled-symbol (token-str package)
  "The symbol a mangled template-name token stands for.  Prefers a type the user registered in
   :crisp-language over a same-named symbol in PACKAGE: a template such as CELL lives in
   crisp.compiler, so interning there minted CRISP.COMPILER::Q-C, which *crisp-types* has never heard
   of, and (+ (~ a) (~ b)) died with \"Cannot operate on Q-C and Q-C\" (endeavour 202).  A symbol
   PACKAGE already has registered wins, which keeps the shadowed primitives (CHAR, FLOAT) as they were."
  (let ((existing (find-symbol token-str package))
        (lang (find-symbol token-str :crisp-language)))
    (flet ((registered-p (sym)
             (and sym (boundp '*crisp-types*)
                  (or (gethash sym *crisp-types*) (gethash sym *crisp-type-aliases*)))))
      (cond ((and lang (not (eq lang existing))
                  (not (registered-p existing))
                  (registered-p lang))
             (log:debug "%unmangled-symbol: ~a resolves to the registered ~s" token-str lang)
             lang)
            (existing existing)
            (t (intern token-str package))))))

(defun reconstruct-one-arg (tokens package)
  "Reads exactly one logical form (atom or template-expr) from tokens."
  (if (null tokens) (values nil nil)
      (let* ((token-str (first tokens))
                (token-sym (if (char= (cl:char token-str 0) #\:)
                               (intern (subseq token-str 1) :keyword)
                               (%unmangled-symbol token-str package)))
                (arity (and *template-arity-lookup-fn*
                            (funcall *template-arity-lookup-fn* token-sym))))

        (if (and arity (> arity 0))
            (multiple-value-bind (args remaining)
                (reconstruct-n-args (rest tokens) arity package)
              (values (list (cons token-sym args)) remaining))
            (values (list token-sym) (rest tokens))))))

(defun reconstruct-n-args (tokens n package)
  "Consumes N arguments from tokens."
  (if (or (<= n 0) (null tokens))
      (values nil tokens)
      ;; We need to reconstruct one argument (which might itself be a template tree)
      ;; But our reconstruct-template-args returns a LIST of args.
      ;; We want effective 'read' behavior: read one form.
      ;; The greedy approach in reconstruct-template-args reads ALL remaining.
      ;; We need a variant that reads ONE form.
      (multiple-value-bind (one-arg-list remaining-after-one)
          (reconstruct-one-arg tokens package)
        (multiple-value-bind (rest-args remaining-after-rest)
            (reconstruct-n-args remaining-after-one (1- n) package)
          (values (cons (first one-arg-list) rest-args) remaining-after-rest)))))



(defun reconstruct-template-args (tokens package)
  "Recursively groups tokens into lists based on template arity.
   tokens: list of strings.
   package: the fallback package for interning.
   Returns: (values property-list remaining-tokens)
   FIX: numeric token strings are parsed as integers before interning as symbols."
  (if (null tokens)
      (values nil nil)
      (let* ((token-str (first tokens))
                ;; Handle keywords specially
                (token-sym (if (char= (cl:char token-str 0) #\:)
                               (intern (subseq token-str 1) :keyword)
                               ;; Try parse as integer first, then find/intern as symbol
                               (multiple-value-bind (n end)
                                   (parse-integer token-str :junk-allowed t)
                                 (if (and n (= end (length token-str)))
                                        n  ; it's a numeric token — return the integer
                                        (%unmangled-symbol token-str package)))))
                (arity (and (not (integerp token-sym))
                               *template-arity-lookup-fn*
                               (funcall *template-arity-lookup-fn* token-sym))))

        (if (and arity (> arity 0))
            ;; It's a template! Consume 'arity' args.
            (multiple-value-bind (args remaining)
                (reconstruct-n-args (rest tokens) arity package)
              (multiple-value-bind (rest-processed rest-remaining)
                  (reconstruct-template-args remaining package)
                (values (cons (cons token-sym args) rest-processed) rest-remaining)))

            ;; Not a template (or arity 0), treat as atom
            (multiple-value-bind (rest-processed rest-remaining)
                (reconstruct-template-args (rest tokens) package)
              (values (cons token-sym rest-processed) rest-remaining))))))

(defun unmangle-template-struct-name (symbol)
  "Attempts to reverse mangling for known parameterized types like CELL.
   Returns the list form (e.g. (CELL FLOAT :GLOBAL :READ-WRITE)) or NIL.
   Returns NIL immediately for uninterned symbols (gensyms produced by
   brand instance differentiation) since they cannot be mangled struct names.
   BUG 186: the tokens come from *186-mangled-name-tokens* when mangle-template-struct-name
   recorded the name; otherwise from splitting on every #\\_ (the old way)."
  (when (symbolp symbol)
    ;; Uninterned gensyms (brand instance types like #:TOKEN-T-204) have no
    ;; package and can never be a mangled struct name.  Return NIL early to
    ;; avoid the (intern name NIL) crash that follows.
    (unless (symbol-package symbol)
      (return-from unmangle-template-struct-name nil))
    (let* ((name (symbol-name symbol))
           (recorded (gethash name *186-mangled-name-tokens*)))
      (if (or recorded (find #\_ name))
          (let* ((parts (or recorded (split-string name #\_)))
                    (base (first parts))
                    (reconstructed (reconstruct-template-args (rest parts) (symbol-package symbol))))
            (when (and recorded (not (equal recorded (split-string name #\_))))
              (log:debug "186: unmangle ~a by recorded tokens ~s -> ~s" name recorded reconstructed))
            (if base
                (let ((base-sym (intern base (symbol-package symbol))))
                  `(,base-sym ,@reconstructed))
                nil))
          ;; No underscore: symbol is a bare type name (e.g. SHIRT -> (SHIRT))
          `(,(intern name (symbol-package symbol)))))))

;;; From src/environment.lisp
;;; =========================

(defun mangle-param-type-name (type)
  "Helper to mangle a type specifier for function names."
  (cond
   ((symbolp type) (string-downcase (symbol-name type)))
   ((and (listp type) (eq (first type) 'keyword) (= (length type) 2))
     (format nil "key_~a" (string-downcase (symbol-name (second type)))))
   ((listp type) (format nil "~{~a~^_~}" (mapcar #'mangle-param-type-name type)))
   (t "unknown")))

(defun mangle-function-variant-name (base-name param-types)
  (let ((suffix (mapcar #'mangle-param-type-name param-types)))
    (intern (format nil "~a_~{~a~^_~}" base-name suffix) (symbol-package base-name))))



(defun mangle-type-spec (type-spec)
  "Creates a string representation of a type spec for name mangling.
   Extended to handle integers (e.g. tensor arity N in canonical list form)."
  (log:debug "mangle-type-spec: ~s (type-of: ~a)" type-spec (type-of type-spec))
  (cond
   ((symbolp  type-spec) (string-downcase (symbol-name type-spec)))
   ((integerp type-spec) (format nil "~a" type-spec))
   ((listp    type-spec) (format nil "~{~a~^_~}" (mapcar #'mangle-type-spec type-spec)))
   (t (error "Cannot mangle unknown type specifier: ~a" type-spec))))

(defun %lazy-variant-name (base-name active-env)
  "BUG 090 (b).  The mangled name of a lazily instantiated &optional / &key variant.
   mangle-function-variant-name joins only the parameter TYPES, and bind-keyword-args represents
   each supplied keyword as a placeholder parameter of type KEYWORD followed by its value -- so
   (scale b :by 3) and (scale c :plus 5) both became SCALE_int_keyword_int, and the second call
   would run the first call's variant.  Here each KEYWORD placeholder is replaced by the NAME of the
   key it introduces (the parameter that follows it): SCALE_int_key-by_int vs SCALE_int_key-plus_int.
   Keys are named in CALL order, so (:by 1 :plus 2) and (:plus 2 :by 1) are separate, both correct,
   variants.  Non-keyword parameters mangle exactly as before."
  (let ((parts (loop for (p next) on active-env
                     collect (if (and (eq (parameter-def-type p) 'keyword) next)
                                 (format nil "key-~a" (string-downcase (symbol-name (parameter-def-name next))))
                                 (mangle-param-type-name (parameter-def-type p))))))
    (intern (format nil "~a_~{~a~^_~}" base-name parts) (symbol-package base-name))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234 -- BUG 171: Lisp punctuation in an LLVM function name
;;;; See tests/spec/234-sort/sort.md.
;;;; ----------------------------------------------------------------------

(defun %171-llvm-symbol-name (name)
  "BUG 171 (endeavour 234).  The LLVM symbol for the Crisp function spelled NAME (a string, already
   carrying its mangled parameter types): lower-cased, - and ~ become _ (as before 234), and every other
   character outside [a-z0-9_$] becomes _X followed by its char code in UPPER-case hex (! -> _X21,
   ? -> _X3F, * -> _X2A, % -> _X25).  PTX identifiers allow only [A-Za-z0-9_$]: llc died on is-even?
   or reset! with 'Symbol name with unsupported characters'.  The escape is upper-case and everything
   else is lower-cased, so it cannot collide with a user's name: is-even? and is-even stay distinct.
   Names with no punctuation are unchanged, so existing modules are byte-identical."
  (let ((s (substitute #\_ #\~ (substitute #\_ #\- (string-downcase name)))))
    (if (every (lambda (c) (or (char<= #\a c #\z) (char<= #\0 c #\9) (char= c #\_) (char= c #\$))) s)
        s
        (with-output-to-string (out)
          (loop for c across s
                do (if (or (char<= #\a c #\z) (char<= #\0 c #\9) (char= c #\_) (char= c #\$))
                       (write-char c out)
                       (format out "_X~:@(~2,'0x~)" (char-code c))))))))

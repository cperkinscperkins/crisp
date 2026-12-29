;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception


;; src/reader.lisp
(in-package :crisp.compiler)


;; Both the defun and the registration must be inside eval-when so the
;; function exists at compile time when ASDF compiles this overlay to fasl.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %read-device-vec-literal (stream char n)
    "Reader macro for ##(...). Transforms ##(e1 e2 ...) into
     (crisp-vec-literal e1 e2 ...) for the Crisp analyzer."
    (declare (ignore char n))
    (let ((elements (read stream t nil t)))
      (unless (listp elements)
        (error "##(...) device vector literal requires a list of elements, e.g. ##(1 2 3)"))
      (cons 'crisp-vec-literal elements)))
  (set-dispatch-macro-character #\# #\# #'%read-device-vec-literal))

;;;; Endeavour 193: real source lines for die / log sites -- while crisp.main reads a .crisp file,
;;;; the `(` reader records each list it reads (cons -> (file . line)) in *193-form-sites*.

(defvar *193-read-file* nil
  "Endeavour 193.  While crisp.main reads a .crisp file: (FILE-NAMESTRING . NEWLINE-OCTET-OFFSETS).
   NIL otherwise, and the `(` reader then does nothing extra.")

(defun %193-newline-offsets (path)
  "Endeavour 193.  A vector of the octet offsets of every LF in the file at PATH."
  (with-open-file (s path :element-type '(unsigned-byte 8))
    (let ((buf (make-array (file-length s) :element-type '(unsigned-byte 8)))
          (out (make-array 64 :adjustable t :fill-pointer 0)))
      (read-sequence buf s)
      (loop for i from 0 below (length buf)
            when (= (aref buf i) 10) do (vector-push-extend i out))
      out)))

(defun %193-line-of (offset newlines)
  "Endeavour 193.  1-based line of octet OFFSET, given the LF offsets NEWLINES (sorted)."
  (1+ (or (position-if (lambda (nl) (>= nl offset)) newlines) (length newlines))))

(defvar *193-orig-paren-reader* (get-macro-character #\())

(defun %193-paren-reader (stream char)
  "Endeavour 193.  The `(` reader macro, recording where each list came from while a .crisp file is
   read (*193-read-file*).  FILE-POSITION is just past the `(`."
  (if *193-read-file*
      (let* ((pos (ignore-errors (file-position stream)))
             (form (funcall *193-orig-paren-reader* stream char)))
        (when (and pos (consp form))
          (setf (gethash form *193-form-sites*)
                (cons (car *193-read-file*) (%193-line-of (1- pos) (cdr *193-read-file*)))))
        form)
      (funcall *193-orig-paren-reader* stream char)))

(set-macro-character #\( #'%193-paren-reader)

(defmacro %193-with-read-file ((path) &body body)
  "Endeavour 193.  Runs BODY with *193-read-file* bound for the .crisp file at PATH."
  `(let ((*193-read-file* (cons (file-namestring ,path) (%193-newline-offsets ,path))))
     ,@body))

;;;; ============================================================================================
;;;; Endeavour 230: def-parameter, -D, and #+ / #- keyed on parameters.
;;;; Design + decision log: tests/spec/230-def-parameter/def-parameter.md.
;;;;
;;;; Everything happens while a .crisp file is READ (every read site binds *package* to
;;;; :crisp-language, and only then do these hooks act):
;;;;   * the `(` reader registers a top-level (def-parameter NAME DEFAULT) and drops it, and replaces
;;;;     parameter symbols in every list it returns by their value token, IN PLACE (endeavour 193 keys
;;;;     source lines on each list's identity);
;;;;   * #+ / #- test parameters, not *features*;
;;;;   * -D values (*230-defines*, set by the CLI / API / spec runner) override defaults as they register.
;;;; initialize-compiler and each read of a compile unit reset the table; compile-module refuses a -D
;;;; naming no def-parameter.
;;;; ============================================================================================

(defvar *230-parameters* (make-hash-table :test 'equal)
  "Endeavour 230.  The def-parameters of the compile unit being read: NAME (upcased string) ->
   plist (:name NAME :type CRISP-TYPE :token TOKEN :value VALUE :source :default|:flag).  TOKEN is
   the Crisp literal put in place of the name (3.0, 7, |100UL|, TRUE); VALUE is its Lisp value
   (a number, or T / NIL for a bool).")

(defvar *230-defines* nil
  "Endeavour 230.  The -D flags of this compile, as given (\"-DSCALE=5\" ...).  Set by the CLI (main),
   bound by the compile API and the spec runner.  Parsed and checked by %230-parsed-defines.")

(defvar *230-substituted* (make-hash-table :test 'eq)
  "Endeavour 230.  Each cons whose CAR the reader replaced by a parameter's value -> the parameter's
   name, so a binding position that held a parameter name can be refused by name (decision 6).
   NOT weak: %230-reset-parameters CLRHASHes it per compile unit, and on SBCL 2.5.11 clrhash of a
   :weakness :key table, then a GC, corrupts it (\"Corrupt NEXT-chain\" errors; the next spec's read
   then hung); 18 in 300 in put_temp_files_here/230-fold/stress.lisp, 0 with a plain table).")

(defvar *230-list-depth* 0
  "Endeavour 230.  How many `(` readers are active: 0 when the list being read is a top-level form.")

(defvar *230-no-substitute* nil
  "Endeavour 230.  True while reading a #+ / #- test or a -D value: no substitution there.")

(defvar *230-in-conditional* nil
  "Endeavour 230.  True while READ takes the form after a #+ / #- whose test held.")

(defvar *230-registered-marker* (make-symbol "230-REGISTERED")
  "Endeavour 230.  What the `(` reader returns for a def-parameter read under #+ / #- (a reader macro
   returning no values there would make READ take the NEXT form as the conditional's).")

(defun %230-fail (fmt &rest args)
  "Endeavour 230.  Signal a crisp-compiler-error whose message is FMT applied to ARGS."
  (let ((msg (apply #'format nil fmt args)))
    (log:debug "230: ~a" msg)
    (error 'crisp-compiler-error :message msg)))

(defun %230-reset-parameters ()
  "Endeavour 230.  Forget the def-parameters (initialize-compiler, and each read of a compile unit --
   crisp-compile reads its files once per target).  The -D flags (*230-defines*) are kept."
  (clrhash *230-parameters*)
  (clrhash *230-substituted*)
  (log:debug "230: parameters reset; -D flags ~s" *230-defines*))

(defun %230-crisp-reading-p ()
  "Endeavour 230.  True while .crisp source is being read for real (not skipped by *read-suppress*)."
  (and (not *read-suppress*)
       (eq *package* (find-package :crisp-language))))

(defun %230-parsed-defines ()
  "Endeavour 230.  *230-defines* as a list of (NAME VALUE-STRING FLAG): NAME upcased.  A flag that is
   not -DNAME=VALUE, or a name given twice, is a compile error."
  (let ((out '()))
    (dolist (flag *230-defines* (nreverse out))
      (let* ((body (subseq flag 2))
             (eq-pos (position #\= body))
             (name (and eq-pos (string-upcase (subseq body 0 eq-pos))))
             (value (and eq-pos (subseq body (1+ eq-pos)))))
        (when (or (null eq-pos) (zerop (length name)) (zerop (length value)))
          (%230-fail "~a: a -D flag is -DNAME=VALUE, without spaces (e.g. -DMAX_INDEX=40)" flag))
        (when (assoc name out :test #'string=)
          (%230-fail "~a: -D~a is given twice" flag (subseq body 0 eq-pos)))
        (push (list name value flag) out)))))

(defparameter *230-parameter-types*
  '(char uchar short ushort int uint long ulong half bfloat16 float double bool)
  "Endeavour 230.  The types a def-parameter can have: the scalar types with a literal form.")

(defun %230-integer-range (type)
  "Endeavour 230.  (values LOW HIGH) of integer TYPE, or NIL when TYPE is not an integer type."
  (case type
    (char (values -128 127))           (uchar (values 0 255))
    (short (values -32768 32767))      (ushort (values 0 65535))
    (int (values (- (expt 2 31)) (1- (expt 2 31))))  (uint (values 0 (1- (expt 2 32))))
    (long (values (- (expt 2 63)) (1- (expt 2 63)))) (ulong (values 0 (1- (expt 2 64))))
    (t nil)))

(defun %230-suffix (type)
  "Endeavour 230.  The literal suffix of TYPE (\"\" for int and float)."
  (ecase type
    (char "C") (uchar "UC") (short "S") (ushort "US") (int "") (uint "U") (long "L") (ulong "UL")
    (half "H") (bfloat16 "BF") (float "") (double "D")))

(defun %230-a-type (type)
  "Endeavour 230.  TYPE with its article, for messages: \"an int\", \"a ulong\"."
  (format nil "~:[a~;an~] ~(~a~)" (eq type 'int) type))

(defun %230-literal (obj)
  "Endeavour 230.  If OBJ is a Crisp literal -- an integer (int), a float (float), a suffixed literal
   (100ul, 0.25d, 0.5h ...) or true / false -- (values CRISP-TYPE LISP-VALUE), else NIL.  A bool's
   value is T / NIL."
  (cond ((integerp obj) (values 'int obj))
        ((floatp obj) (values 'float obj))
        ((and (symbolp obj) obj (not (eq obj t)) (not (keywordp obj)))
         (let ((lit (ignore-errors (%try-parse-typed-literal obj nil))))
           (when (and lit (semantic-literal-p lit))
             (let ((type (semantic-literal-value-type lit))
                   (value (semantic-literal-value lit)))
               (if (eq type 'bool)
                   (values 'bool (eql value 1))
                   (values type value))))))
        (t nil)))

(defun %230-d-token (name type value-string flag)
  "Endeavour 230 (decision 3).  The token and value -D gives parameter NAME of TYPE: VALUE-STRING read
   as TYPE.  The suffix may be left off; the value must fit TYPE; a suffix, if given, must match.
   Returns (values TOKEN VALUE)."
  (when (eq type 'bool)
    (cond ((string-equal value-string "true") (return-from %230-d-token (values (intern "TRUE" :crisp-language) t)))
          ((string-equal value-string "false") (return-from %230-d-token (values (intern "FALSE" :crisp-language) nil)))
          (t (%230-fail "~a: ~a is a bool parameter; give it true or false" flag name))))
  (let* ((obj (handler-case
                  (let ((*package* (find-package :crisp-language))
                        (*read-eval* nil)
                        (*230-no-substitute* t))
                    (multiple-value-bind (o end) (read-from-string value-string)
                      (if (string= "" (string-trim " " (subseq value-string end))) o '%230-junk)))
                (error () '%230-junk)))
         (not-literal (lambda ()
                        (%230-fail "~a: a -D value must be a literal (a number, or true / false), not an expression"
                                   flag))))
    (when (or (consp obj) (eq obj '%230-junk)) (funcall not-literal))
    (multiple-value-bind (lit-type lit-value) (%230-literal obj)
      (unless lit-type (funcall not-literal))
      (when (eq lit-type 'bool)
        (%230-fail "~a: ~a is ~a parameter, and ~a is a bool" flag name (%230-a-type type) value-string))
      (let ((suffixed (symbolp obj)))
        (when (and suffixed (not (eq lit-type type)))
          (%230-fail "~a: ~a is ~a parameter, and ~a is ~a; leave the suffix off or write it as ~a"
                     flag name (%230-a-type type) value-string (%230-a-type lit-type) (%230-a-type type)))
        (multiple-value-bind (lo hi) (%230-integer-range type)
          (cond
            (lo                                  ; an integer parameter
             (unless (integerp lit-value)
               (%230-fail "~a: ~a is ~a parameter, and ~a is not an integer" flag name (%230-a-type type) value-string))
             (unless (<= lo lit-value hi)
               (%230-fail "~a: ~a is ~a parameter, and ~a is out of its range (~d to ~d)"
                          flag name (%230-a-type type) value-string lo hi))
             (values (cond (suffixed obj)
                           ((eq type 'int) lit-value)
                           (t (intern (format nil "~d~a" lit-value (%230-suffix type)) :crisp-language)))
                     lit-value))
            (t                                   ; a floating parameter
             (let ((digits (if (integerp lit-value) (format nil "~d.0" lit-value) (string-trim " " value-string))))
               (values (cond (suffixed obj)
                             ((eq type 'float) (cl:float lit-value 1.0))
                             (t (intern (string-upcase (format nil "~a~a" digits (%230-suffix type)))
                                        :crisp-language)))
                       (if (eq type 'double) (coerce lit-value 'double-float) (cl:float lit-value 1.0)))))))))))

(defun %230-c-identifier-p (name)
  "Endeavour 230 (decision 7).  True when string NAME follows the C identifier rules."
  (and (plusp (length name))
       (not (digit-char-p (cl:char name 0)))
       (every (lambda (c) (or (alphanumericp c) (char= c #\_))) name)))

(defun %230-register (form)
  "Endeavour 230.  Register the top-level (def-parameter NAME DEFAULT), with a -D override if one was
   given.  Every rule of decisions 2 and 7 is checked here, as the form is read."
  (let ((args (cdr form)))
    (unless (and args (symbolp (first args)) (first args) (not (keywordp (first args))))
      (%230-fail "def-parameter needs a name and a default value, e.g. (def-parameter MAX_INDEX 100ul)"))
    (let* ((sym (first args))
           (name (symbol-name sym)))
      (unless (%230-c-identifier-p name)
        (%230-fail "~a: a def-parameter name follows the C identifier rules (letters, digits and underscores, not starting with a digit), e.g. ~a"
                   name (substitute #\_ #\- name)))
      (unless (cdr args)
        (%230-fail "def-parameter ~a needs a default value, e.g. (def-parameter ~a 0); its literal form is the parameter's type"
                   name name))
      (when (cddr args)
        (%230-fail "def-parameter ~a takes a name and a default value only; the default's literal form is the type (100ul, 1.0d, true ...)"
                   name))
      (when (gethash name *230-parameters*)
        (%230-fail "~a is already a def-parameter" name))
      (let ((default (second args)))
        (multiple-value-bind (type value) (%230-literal default)
          (unless type
            (%230-fail "def-parameter ~a: the default must be a literal -- a number such as 100ul or 1.5, or true / false -- not ~s"
                       name default))
          (unless (member type *230-parameter-types*)
            (%230-fail "def-parameter ~a: ~(~a~) is not a parameter type" name type))
          (let* ((define (find name (%230-parsed-defines) :key #'first :test #'string=))
                 (rec (if define
                          (multiple-value-bind (tok val) (%230-d-token name type (second define) (third define))
                            (list :name name :type type :token tok :value val :source :flag))
                          (list :name name :type type :token default :value value :source :default))))
            (setf (gethash name *230-parameters*) rec)
            (log:debug "230: def-parameter ~s" rec)
            rec))))))

(defun %230-def-parameter-form-p (form)
  "Endeavour 230.  True when FORM is (def-parameter ...)."
  (and (consp form) (symbolp (car form)) (string= (symbol-name (car form)) "DEF-PARAMETER")))

(defun %230-parameter-of (sym)
  "Endeavour 230.  The record of the parameter named by symbol SYM, or NIL."
  (and sym (symbolp sym) (not (keywordp sym)) (not (eq sym t))
       (gethash (symbol-name sym) *230-parameters*)))

(defun %230-substitute-list (list)
  "Endeavour 230.  Replace, IN PLACE, every element of LIST that names a parameter by the parameter's
   token (inner lists were handled when they were read).  Records each replaced cons."
  (loop for cell on list
        while (consp cell)
        do (let ((rec (%230-parameter-of (car cell))))
             (when rec
               (setf (car cell) (getf rec :token))
               (setf (gethash cell *230-substituted*) (getf rec :name))))))

(defparameter *230-loop-forms*
  '("DOTIMES" "DOTIMES+" "DEC-TIMES" "DEC-TIMES+" "DEC-TIMES-BY-HALF" "DEC-TIMES-BY-HALF+"
    "DEC-TIMES-BY-FACTOR" "DEC-TIMES-BY-FACTOR+" "DO-TIMES-BY-DOUBLING" "DO-TIMES-BY-DOUBLING+"
    "DO-TIMES-BY-MULTIPLY" "DO-TIMES-BY-MULTIPLY+" "DO-POWER-STEP" "DO-POWER-STEP+"
    "DEC-POWER-STEP" "DEC-POWER-STEP+")
  "Endeavour 230.  The forms whose second element is (VAR ...): a parameter may not be VAR.")

(defun %230-check-rebinding (form)
  "Endeavour 230 (decision 6).  Refuse FORM when it binds or sets a parameter's name: a let binding,
   a loop variable, a function or kernel name or parameter, or set!'s place."
  (flet ((check (cell)
           (let ((name (and (consp cell) (gethash cell *230-substituted*))))
             (when name
               (%230-fail "~a is a def-parameter: a value, not a variable -- it cannot be bound or set!; rename the variable"
                          name)))))
    (let ((op (and (symbolp (car form)) (symbol-name (car form)))))
      (cond
        ((null op))
        ((string= op "LET")
         (when (listp (second form))
           (dolist (b (second form))
             (when (consp b)
               (loop for cell on b while (consp (cdr cell)) do (check cell))))))
        ((member op *230-loop-forms* :test #'string=)
         (check (and (consp (second form)) (second form))))
        ((member op '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT" "DEF-GRID-FUNCTION") :test #'string=)
         (check (cdr form))
         (when (listp (third form))
           (loop for cell on (third form) while (consp cell) do (check cell))))
        ((string= op "SET!")
         (check (cdr form)))))))

(defun %230-paren-reader (stream char)
  "Endeavour 230.  The `(` reader: endeavour 193's (source lines), then, while .crisp source is read,
   a top-level def-parameter is registered and dropped, and parameter names are replaced by their
   values in the list read."
  (if (not (%230-crisp-reading-p))
      (%193-paren-reader stream char)
      (let* ((top (zerop *230-list-depth*))
             (form (let ((*230-list-depth* (1+ *230-list-depth*)))
                     (%193-paren-reader stream char))))
        (cond
          ((%230-def-parameter-form-p form)
           (unless top
             (%230-fail "def-parameter is a top-level form: ~s" form))
           (%230-register form)
           ;; dropped: no values (READ goes on to the next form), or under #+ / #- the marker
           (if *230-in-conditional* *230-registered-marker* (values)))
          (t
           (when (and (consp form) (not *230-no-substitute*) (plusp (hash-table-count *230-parameters*)))
             (%230-substitute-list form)
             (%230-check-rebinding form))
           form)))))

(defun %230-feature-true-p (test sign)
  "Endeavour 230 (decision 5).  The truth of the #+ / #- TEST: a parameter name (false is false and
   numeric zero), or (not e) / (and e ...) / (or e ...).  SIGN is #\\+ or #\\- (for messages)."
  (labels ((fail-shape ()
             (%230-fail "#~a~(~s~): a #+ / #- test is a def-parameter name, or (not ..) / (and ..) / (or ..) of them"
                        sign test))
           (truth (e)
             (cond
               ((and (symbolp e) e (not (keywordp e)))
                (let ((rec (gethash (symbol-name e) *230-parameters*)))
                  (unless rec
                    (%230-fail "#~a~(~a~): there is no def-parameter named ~a (a def-parameter must come before the #~a that tests it)"
                               sign (if (eq e test) e (format nil "~s" test)) (symbol-name e) sign))
                  (let ((v (getf rec :value)))
                    (if (numberp v) (not (zerop v)) (and v t)))))
               ((and (consp e) (symbolp (car e)))
                (let ((op (symbol-name (car e))))
                  (cond ((and (string= op "NOT") (= (length e) 2)) (not (truth (second e))))
                        ((string= op "AND") (every #'truth (cdr e)))
                        ((string= op "OR") (some #'truth (cdr e)))
                        (t (fail-shape)))))
               (t (fail-shape)))))
    (truth test)))

(defun %230-read-conditional (stream sign)
  "Endeavour 230.  Read #+ / #- (SIGN #\\+ / #\\-) in .crisp source: the test, then the next form,
   which is returned when the test agrees with SIGN and skipped otherwise."
  (let* ((test (let ((*230-no-substitute* t)) (read stream t nil t)))
         (keep (eq (%230-feature-true-p test sign) (char= sign #\+))))
    (log:debug "230: #~a~s -> ~:[skip~;read~]" sign test keep)
    (if keep
        (let ((form (let ((*230-in-conditional* t)) (read stream t nil t))))
          (if (eq form *230-registered-marker*) (values) form))
        (let ((*read-suppress* t))
          (read stream t nil t)
          (values)))))

(defvar *230-cl-sharp-plus* (get-dispatch-macro-character #\# #\+)
  "Endeavour 230.  SBCL's own #+, used for everything that is not .crisp source.")

(defvar *230-cl-sharp-minus* (get-dispatch-macro-character #\# #\-)
  "Endeavour 230.  SBCL's own #-, used for everything that is not .crisp source.")

(defun %230-sharp-plus (stream sub-char arg)
  "Endeavour 230.  #+ : on parameters in .crisp source, SBCL's otherwise."
  (if (%230-crisp-reading-p)
      (%230-read-conditional stream #\+)
      (funcall *230-cl-sharp-plus* stream sub-char arg)))

(defun %230-sharp-minus (stream sub-char arg)
  "Endeavour 230.  #- : on parameters in .crisp source, SBCL's otherwise."
  (if (%230-crisp-reading-p)
      (%230-read-conditional stream #\-)
      (funcall *230-cl-sharp-minus* stream sub-char arg)))

(defun %230-check-defines-used ()
  "Endeavour 230.  After the whole compile unit is read: every -D must name a def-parameter."
  (dolist (d (%230-parsed-defines))
    (unless (gethash (first d) *230-parameters*)
      (%230-fail "~a: there is no def-parameter named ~a" (third d) (first d)))))

(defun %230-param-of-token (sym)
  "Endeavour 230.  The record of the parameter whose value token is the symbol SYM, or NIL."
  (and (symbolp sym)
       (loop for rec being the hash-values of *230-parameters*
             when (and (symbolp (getf rec :token)) (eq (getf rec :token) sym)) return rec)))

(defun %230-macroexpand-hook (expander form env)
  "Endeavour 230.  *macroexpand-hook*, while a compile unit has def-parameters:
   * a parameter NAME evaluated by a defmacro's own Lisp code -- the unquoted ,GAIN of a backquote,
     which the comma reader hides from substitution -- takes the parameter's value token (USE-VALUE);
   * a suffixed value token (|3U| is a symbol to Lisp, so an unbound variable there) gets an error
     naming the parameter and the fix, not SBCL's \"The variable |3U| is unbound\"."
  (if (zerop (hash-table-count *230-parameters*))
      (funcall expander form env)
      (handler-bind
          ((unbound-variable
             (lambda (c)
               (let* ((sym (cell-error-name c))
                      (named (%230-parameter-of sym))
                      (rec (%230-param-of-token sym)))
                 (cond
                   (named
                    (log:debug "230: macro logic evaluated parameter ~a -> ~s" (getf named :name) (getf named :token))
                    (use-value (getf named :token) c))
                   ((and rec (eq (getf rec :type) 'bool))
                    (%230-fail "~a is a bool parameter (~(~a~)); a macro's own logic cannot test it -- use #+~(~a~) / #-~(~a~) around the forms instead"
                               (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :name)))
                   (rec
                    (%230-fail "~a is ~(~a~); a macro's own logic needs an unsuffixed default, such as (def-parameter ~a ~a)"
                               (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :value))))))))
        (funcall expander form env))))

(defun %230-serialize-parameters (stream)
  "Endeavour 230.  The .metacrisp (:parameters ...) section: each parameter's name, type, value (a bool
   as :true / :false) and source (:default or :flag).  Nothing when there are none."
  (when (plusp (hash-table-count *230-parameters*))
    (format stream "(:parameters~%")
    (dolist (rec (sort (alexandria:hash-table-values *230-parameters*) #'string< :key (lambda (r) (getf r :name))))
      (let ((v (getf rec :value)))
        (format stream "  (:name ~s :type ~s :value ~s :source ~s)~%"
                (getf rec :name)
                (intern (symbol-name (getf rec :type)) :keyword)
                (if (eq (getf rec :type) 'bool) (if v :true :false) v)
                (getf rec :source))))
    (format stream ")~%~%")))

;; Endeavour 230: install the readers and the macroexpand hook (each gated on .crisp source / a parameter table).
(set-macro-character #\( #'%230-paren-reader)
(set-dispatch-macro-character #\# #\+ #'%230-sharp-plus)
(set-dispatch-macro-character #\# #\- #'%230-sharp-minus)
(setf *macroexpand-hook* #'%230-macroexpand-hook)

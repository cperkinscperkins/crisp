;; overlays/spec-runner-overlay.lisp
(in-package :crisp.spec-runner)
;; EMPTY as of 2026-12-19 -- endeavour 225's %vad-compile-spv (a PTX compile that needs libdevice links it)
;; replaced the copy in tests/run-specs.lisp.
;; EMPTY as of 2026-11-14 -- endeavours 216 / 217's validators (%216-check-one-warp,
;; validate-ptx-216-*, validate-ptx-217-*) folded into tests/run-specs.lisp after the 212 validators.
;; EMPTY as of 2026-11-11 -- validate-ptx-tcgen05-acc-ring / -qint-ring (the "], 512;" needle),
;; endeavour 213's validate-ptx-tcgen05-transb(-ring) and endeavour 215's
;; validate-ptx-tcgen05-vector-stores-f32 / -f16 folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-11 -- endeavours 211 / 212's validators (%211-helper-names,
;; validate-ptx-211-shift-rotate, validate-spv-211-helpers-noinline, validate-ptx-212-vote,
;; validate-spv-212-vote) folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-09 -- endeavour 210's validators (validate-ptx-tma-grid-constant,
;; validate-ptx-transform-scale3, validate-ptx-wgmma-store-pairs-only) folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-06 -- endeavour 208's tcgen05 validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-04 -- endeavour 207's sync int8 validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-02 -- BUG 135's validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-10-30 -- endeavours 200 / 201 folded into tests/run-specs.lisp: %200-helper-names,
;; validate-ptx-200-helpers-inline, validate-spv-200-helpers-noinline (before main); %vad-resolve-symbolic-size
;; (:match-global-size) replaced in place.
;; EMPTY as of 2026-10-29 -- endeavours 196-199's validators folded into tests/run-specs.lisp.

;; tests/run-specs.lisp -- REPLACES %vad-elem-bytes-of-type (endeavour 228: 32-bit integer vector inputs)
(defun %vad-elem-bytes-of-type (type-spec)
  "Bytes per element for a declared parameter TYPE-SPEC, or NIL when it is not a shaped
   numeric type this cares about.

   Reads the element symbol out of a `(matrix ELEM ...)` / `(vector ELEM ...)` /
   `(tensor ELEM RANK ...)` form as written in the .metacrisp :declared-signature.  Only the
   16-bit answer actually changes any behaviour; float is returned too so the caller's alist
   is complete and self-describing rather than a list of exceptions.

   Endeavour 228: a 32-bit INTEGER element answers :uint32 / :int32 (4 bytes, and the CFFI type
   the runner writes it as), so an integer vector input -- a reduce-segments kernel's CSR
   offsets -- is written as integers rather than as float bit patterns."
  (when (and (consp type-spec) (symbolp (first type-spec)))
    (let ((head (symbol-name (first type-spec)))
          (elem (second type-spec)))
      (when (and (member head '("MATRIX" "VECTOR" "TENSOR") :test #'string-equal)
                 (symbolp elem))
        (cond ((member (symbol-name elem) '("HALF" "BFLOAT16") :test #'string-equal) 2)
              ((string-equal (symbol-name elem) "FLOAT")  4)
              ((string-equal (symbol-name elem) "DOUBLE") 8)
              ((string-equal (symbol-name elem) "UINT")   :uint32)
              ((string-equal (symbol-name elem) "INT")    :int32)
              (t nil))))))

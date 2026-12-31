;; overlays/spec-runner-overlay.lisp
(in-package :crisp.spec-runner)
;; EMPTY as of 2026-12-28 -- endeavour 230 (-D in spec directives) folded into tests/run-specs.lisp: parse-hoist-flags,
;; compile-crisp-file-to-ir-string and the four run-spec-*binary replaced; %230-check-fail-defines added; the two
;; capture wrappers merged (run-spec-file's let* binds *230-defines*; run-single-spec-pass wraps its body).
;; EMPTY as of 2026-12-28 -- endeavour 228's %vad-elem-bytes-of-type (32-bit integer vector inputs: CSR
;; offsets written as integers) replaced the copy in tests/run-specs.lisp.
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

;;;; ---------------------------------------------------------------------------------------------
;;;; BUG 120 (2026-12-31, 234 follow-up): the SPIR-V helpers are no longer noinline.  The two
;;;; *-helpers-noinline validators are replaced by *-helpers-inlinable ones (specs 200/01, 211/04).
;;;; ---------------------------------------------------------------------------------------------

;; tests/run-specs.lisp
(defun %120-dontinline-crisp-helpers (txt)
  "The __crisp_* helper functions in the llvm-spirv text TXT whose FunctionControl has DontInline (2),
   as \"name (control c)\" strings.  A helper LLVM already inlined away has no Function line and is not
   listed."
  (let ((bad nil))
    (cl-ppcre:do-register-groups (id nm) ("Name (\\d+) \"(__crisp_[^\"]*)\"" txt)
      (let ((ctl (cl-ppcre:register-groups-bind (c) ((format nil "(?m)^5 Function \\d+ ~a (\\d+) " id) txt)
                   (parse-integer c))))
        (when (and ctl (logtest ctl 2))
          (push (format nil "~a (control ~a)" nm ctl) bad))))
    (nreverse bad)))

;; tests/run-specs.lisp
(defun %120-check-helpers-inlinable (label spv-path)
  "BUG 120: pass when no __crisp_* helper in the SPIR-V at SPV-PATH keeps FunctionControl DontInline.
   LABEL names the endeavour in the log.  Passes with a note when llvm-spirv is unavailable."
  (let ((txt (crisp.compiler::%spv-disasm spv-path)))
    (if (null txt)
        (progn (format t "  NOTE: llvm-spirv unavailable; DontInline not checked~%") t)
        (let ((bad (%120-dontinline-crisp-helpers txt)))
          (log:debug "~a: DontInline helpers ~a" label bad)
          (if bad
              (progn (format t "  FAIL: helpers still DontInline: ~{~a~^, ~}~%" bad) nil)
              t)))))

;; tests/run-specs.lisp
(defun validate-spv-200-helpers-inlinable (spv-path)
  "Endeavour 200 / BUG 138, then BUG 120 (2026-12-31): on SPIR-V no ash / popcount helper (nor any other
   __crisp_* helper) carries FunctionControl DontInline -- IGC inlines them.  Replaces
   validate-spv-200-helpers-noinline."
  (%120-check-helpers-inlinable "validate-spv-200-helpers-inlinable" spv-path))

;; tests/run-specs.lisp
(defun validate-spv-211-helpers-inlinable (spv-path)
  "Endeavour 211, then BUG 120 (2026-12-31): on SPIR-V no __crisp_shift_* / __crisp_rotate_* helper (nor
   any other __crisp_* helper) carries FunctionControl DontInline.  Replaces
   validate-spv-211-helpers-noinline."
  (%120-check-helpers-inlinable "validate-spv-211-helpers-inlinable" spv-path))

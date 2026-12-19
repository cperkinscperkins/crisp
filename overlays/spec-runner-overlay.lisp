;; overlays/spec-runner-overlay.lisp
(in-package :crisp.spec-runner)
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

;; tests/run-specs.lisp  (REPLACES %vad-compile-spv: a PTX compile that needs libdevice links it)
(defun %vad-compile-spv (file &key differentiate precision denormal
                                   (target "spv") arch)
  "Compiles FILE to a device module via the crisp-compile binary.

   TARGET is the --ir-target value and also the output extension: \"spv\"
   for the SPIR-V runtimes (:l0 / :opencl) and \"ptx\" for :cuda
   (endeavor 147).  ARCH, when given, is forwarded as --ir-target-arch --
   an sm_90a kernel (TMA / wgmma) will not compile without it, and the
   spec's own HOIST-ARCH directive is the source of truth.

   When DIFFERENTIATE is T, passes --differentiate and expects
   <basename>_grad.<target>.  PRECISION (:fast/:ieee) and DENORMAL
   (:ftz/:preserve), when given, are forwarded as --math-precision /
   --denormal-handling so the fwd + bwd kernels are compiled under the
   same FP mode (Endeavor 128 Phase 5).
   A PTX compile that fails only for want of libdevice is retried with
   $CUDA_HOME/nvvm/libdevice/libdevice.10.bc linked (endeavour 225).
   Returns the output pathname on success, NIL on error."
  (let* ((bin (get-binary-path))
         (base-name (if differentiate
                        (format nil "~a_grad" (pathname-name file))
                        (pathname-name file)))
         (out-path (make-pathname :name base-name :type target :defaults file))
         (args (list (uiop:native-namestring file)
                     (format nil "--ir-target=~a" target)
                     ;; --metadata emits a sibling .metacrisp s-expression
                     ;; file with the kernel's :physical-signature,
                     ;; :declared-signature, and :implicit-params.  The
                     ;; verify-autodiff runner needs the implicit-params
                     ;; list to bind backward-kernel local-scratch tiles.
                     "--metadata"
                     (format nil "--log-level=~a" cl-user::*log-level*))))
    ;; Endeavor 145 (P6): an MMA kernel's shape comes from the active hardware profile, so
    ;; the verify compile must SELECT it exactly as the hoist path does -- otherwise
    ;; mma-accumulate-via-tile falls back to the NVIDIA default and rejects the spec's
    ;; shape.  Driven by the spec's HOIST-HARDWARE-PROFILE directive.
    (when *compile-hardware-profile*
      (push (format nil "--hardware-profile=~a" *compile-hardware-profile*) args))
    ;; Endeavor 147: forward HOIST-ARCH.  The hoist path has always done this
    ;; (see run-spec-with-hoist); the verify path never did, because it only
    ;; ever targeted SPV.  A :block / wgmma kernel needs sm_90a here or the
    ;; compile fails the arch gate long before any gradient is computed.
    (when arch
      (push (format nil "--ir-target-arch=~a" arch) args))
    (when differentiate (push "--differentiate" args))
    (when precision
      (push (format nil "--math-precision=~a" (string-downcase (symbol-name precision))) args))
    (when denormal
      (push (format nil "--denormal-handling=~a" (string-downcase (symbol-name denormal))) args))
    (when (probe-file out-path) (delete-file out-path))
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) args)
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore output))
      ;; Endeavour 225 (BUG 208's CUDA check): a PTX kernel with a transcendental needs libdevice,
      ;; which an FFI-LINK spec gets -- but FFI-LINK specs never reach VERIFY-AUTODIFF.  When the
      ;; compile fails for exactly that reason and $CUDA_HOME has libdevice, compile again with it
      ;; linked (a .bc argument before the file).  Every other compile is untouched.
      (let ((libdevice (and (string= target "ptx")
                            (not (zerop exit-code))
                            (search "requires libdevice" error-output)
                            (%ffi-resolve-prebuilt-bc "$CUDA_HOME/nvvm/libdevice/libdevice.10.bc" file))))
        (when libdevice
          (format t "~&VERIFY-AUTODIFF: ~a compile needs libdevice; linking ~a~%"
                  (if differentiate "backward" "forward") libdevice)
          (multiple-value-setq (output error-output exit-code)
            (uiop:run-program (list* (uiop:native-namestring bin) (uiop:native-namestring libdevice) args)
              :output :string :error-output :string :ignore-error-status t))))
      (cond
       ((not (zerop exit-code))
        (format *error-output* "~&VERIFY-AUTODIFF: ~a compile failed (exit ~a)~%~a~%"
                (if differentiate "backward" "forward") exit-code error-output)
        nil)
       ((not (probe-file out-path))
        (format *error-output* "~&VERIFY-AUTODIFF: ~a ~:@(~a~) not produced at ~a~%"
                (if differentiate "backward" "forward") target out-path)
        nil)
       (t out-path)))))

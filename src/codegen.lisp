;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception


;; src/codegen.lisp
;; Forced update to clear stale FASL
(in-package :crisp.compiler)

;;; ---- migrated from overlays/crisp-compiler-overlay.lisp (endeavour 152) ----

(defun %coop-length (builder module mat-val elem-llvm rows cols use)
  "Emit OpCooperativeMatrixLengthKHR(MAT-VAL) -> i32, the number of components THIS
   invocation holds.  Runtime value by design (see the header).

   The name carries a _use_rows_cols suffix for the same reason the Load/Store builtins do:
   %coop-call reuses a declaration by NAME, so two different coop types under one name would
   collide on the second call's signature.  The translator matches on the prefix — verified
   by a one-off spike during endeavour 150, which emitted the real instruction."
  (%coop-call builder module
              (format nil "__spirv_CooperativeMatrixLengthKHR_~d_~d_~d" use rows cols)
              (crisp.llvm-bindings::llvm-int32-type)
              (list (%coop-type elem-llvm rows cols use))
              (list mat-val)))

(defun %coop-access-chain (builder module mat-ptr idx-i64)
  "Emit OpAccessChain(MAT-PTR, IDX) -> ptr to component IDX of the cooperative matrix that
   MAT-PTR points at.  Needs no name suffix: with opaque pointers the signature is
   (ptr, i64) -> ptr for every coop type."
  (%coop-call builder module "__spirv_AccessChain"
              (%coop-ptr-type 0)
              (list (%coop-ptr-type 0) (crisp.llvm-bindings::llvm-int64-type))
              (list mat-ptr idx-i64)))

(defvar *cluster-degrade-warned* (make-hash-table :test #'eq)
  "Kernels we have already emitted the cluster-degrade diagnostic for, so a
   multi-pass compile does not repeat it once per pass.")

(defun %warn-cluster-degraded (kernel-name declared)
  "Endeavor 152 rung 05: a kernel declaring cluster-size on a target without cluster
   support still computes the correct answer -- every multicast becomes an ordinary
   per-workgroup load and the traffic reduction the declaration was written for is
   simply gone, with nothing in the output to reveal it.

   Unlike sync-cluster, whose degrade to sync-workgroup is semantically exact and free,
   THIS degrade costs bandwidth.  So it is never silent."
  (unless (gethash kernel-name *cluster-degrade-warned*)
    (setf (gethash kernel-name *cluster-degrade-warned*) t)
    (log:warn "Kernel ~a declares (cluster-size :set-to ~a) but the selected target (~a~@[/~a~]) has no cluster support -- the effective cluster extent is 1.  The kernel is still CORRECT, but any multicast becomes an ordinary per-workgroup load and the bandwidth reduction is lost.  Clusters require NVIDIA sm_90 or later.  The effective extent is recorded in the kernel metadata; assert on that rather than on a timing number."
              kernel-name declared *target-backend*
              (and (eq *target-backend* :ptx) *ir-target-arch*))))

(defun %record-effective-cluster-dims (kernel-name dims)
  "Write the effective cluster extent into KERNEL-NAME's dispatch plist.
   Returns T if this is the first time (so the caller may warn once)."
  (let* ((plist (gethash kernel-name *kernel-dispatch-declarations*))
         (first-time (null (getf plist :effective-cluster-size))))
    (when plist
      (setf (getf plist :effective-cluster-size) dims)
      (setf (gethash kernel-name *kernel-dispatch-declarations*) plist))
    first-time))

(defun %apply-cluster-dims-attribute (func semantic-function module)
  "Endeavor 152: stamp the cluster dimensions on a PTX entry point, and record what
   was actually built.

   Emits the nvvm.cluster_dim function attribute, which LLVM 21 lowers to
   .explicitcluster + .reqnctapercluster x, y, z on the .entry.  Baking the shape into
   the PTX is what makes the host/kernel agreement DRIVER-ENFORCED rather than a
   convention the hoisting code is trusted to honour.

   Gated on CAPABILITY, not merely on the backend: clusters need sm_90+, so a default
   (sm_80) PTX compile degrades to extent 1 and warns rather than emitting a directive
   the target cannot honour."
  (let* ((kname (semantic-function-name semantic-function))
         (decls (and kname (gethash kname *kernel-dispatch-declarations*)))
         (dims  (and decls (getf decls :cluster-size))))
    (when (and dims (> (reduce (function *) dims) 1))
      (cond
        ((and (eq *target-backend* :ptx)
              (%arch-supports-clusters-p (or *ir-target-arch* :sm_80)))
         (let* ((ctx  (llvm-get-module-context module))
                (key  "nvvm.cluster_dim")
                (val  (format nil "~{~a~^,~}" dims))
                (attr (llvm-create-string-attribute ctx key (length key) val (length val))))
           (log:info "Kernel ~a: stamping cluster dims ~a (.reqnctapercluster)" kname val)
           (llvm-add-attribute-at-index func +llvm-attribute-function-index+ attr)
           (%record-effective-cluster-dims kname dims)))
        (t
         (when (%record-effective-cluster-dims kname (list 1 1 1))
           (%warn-cluster-degraded kname dims)))))))

;; Endeavour 182 -- launch bounds from the occupancy target.
(defun %effective-occupancy-target (kname)
  "Endeavour 182.  The threads-per-compute-unit target for entry point KNAME, and where it came from:
   (values N :declared), (values N :profile), or NIL.  A declaration always wins -- including
   (occupancy-target nil), which turns the bound off.  The profile's :stream-occupancy-target applies
   only to a kernel whose own body has a stream loop."
  (multiple-value-bind (declared present) (gethash kname *kernel-occupancy-targets*)
    (cond (present (if declared (values declared :declared) nil))
          ((gethash kname *stream-functions*)
           (let ((n (getf (active-hardware-profile) :stream-occupancy-target)))
             (if n (values n :profile) nil)))
          (t nil))))

;;;; ----------------------------------------------------------------------
;;;; BUG 135 -- register budgets reported, launch bounds stamped
;;;; See tests/spec/182-nvidia-register-budget/register-budget.md.
;;;; ----------------------------------------------------------------------

(defun %report-register-budget (kname)
  "BUG 135.  Warns when the registers KNAME is known to reserve exceed a declared budget.  The
   estimate counts explicit reservations only, so a kernel can exceed its budget without this
   firing.  Also says when a normative (max-registers N) has no lowering on this backend."
  (let* ((entry (gethash kname *kernel-register-budgets*))
         (max-regs (getf entry :max))
         (warn-regs (getf entry :warn)))
    (when entry
      (let ((estimate (%kernel-registers-per-thread kname)))
        (log:debug "Kernel ~a: register estimate ~a, budgets max ~a warn ~a"
                   kname estimate max-regs warn-regs)
        (dolist (budget (remove nil (list max-regs warn-regs)))
          (when (> estimate budget)
            (format *error-output*
                    "WARNING: Register pressure for '~a' is estimated at ~a, exceeding the declared budget of ~a.  This may lead to reduced occupancy.~%"
                    kname estimate budget))))
      (when (and max-regs (not (eq *target-backend* :ptx)))
        (format *error-output*
                "WARNING: (max-registers ~a) on '~a' has no effect on this backend.~%"
                max-regs kname)))))

(defun %apply-occupancy-bound (func kname module)
  "Endeavour 182.  On PTX, stamps entry point FUNC with its launch bounds for its occupancy target:
   \"nvvm.maxntid\" (the workgroup extents) and \"nvvm.minctasm\" (target / workgroup size, the minimum
   number of resident workgroups per compute unit), which LLVM lowers to .maxntid / .minnctapersm.
   ptxas derives its register budget from them.  Nothing on other backends: launch bounds are a PTX
   construct.  A PROFILE target this kernel cannot express (no compile-time workgroup size, or a
   workgroup bigger than the target) is skipped with a note; a DECLARED one was refused at analysis.

   BUG 135: a workgroup above *launch-bound-workgroup-threshold* gets \"nvvm.maxntid\" with no target,
   because ptxas then keeps the kernel under the true launch ceiling (168 registers at 288 threads).
   Below it the bound must NOT be automatic: it cannot help, and on every kernel it changed the code of
   229 of 408 and raised registers in 106, which lowers occupancy.  (occupancy-target nil) still
   means no bounds at all.  A (max-registers N) becomes \"nvvm.maxnreg\"."
  (%report-register-budget kname)
  (when (eq *target-backend* :ptx)
    (let* ((decls (gethash kname *kernel-dispatch-declarations*))
           (local-decl (getf decls :local-size))
           (dims (and local-decl (%declared-local-size-dims (list local-decl))))
           (wg (and dims (reduce #'* dims)))
           (max-regs (getf (gethash kname *kernel-register-budgets*) :max))
           (opted-out (multiple-value-bind (declared present)
                          (gethash kname *kernel-occupancy-targets*)
                        (and present (null declared))))
           (maxntid (and dims (format nil "~{~a~^,~}" dims)))
           (ctx (llvm-get-module-context module)))
      (flet ((stamp (key val)
               (llvm-add-attribute-at-index
                func +llvm-attribute-function-index+
                (llvm-create-string-attribute ctx key (length key) val (length val)))))
        (when max-regs
          (log:info "Kernel ~a: (max-registers ~a) -> .maxnreg ~a" kname max-regs max-regs)
          (stamp "nvvm.maxnreg" (format nil "~a" max-regs)))
        (multiple-value-bind (target source) (%effective-occupancy-target kname)
          (cl:cond
            ((and target wg (>= target wg))
             (let ((minctasm (format nil "~a" (floor target wg))))
               (log:info "Kernel ~a: ~(~a~) occupancy target ~a -> .maxntid ~a, .minnctapersm ~a"
                         kname source target maxntid minctasm)
               (stamp "nvvm.maxntid" maxntid)
               (stamp "nvvm.minctasm" minctasm)))
            (t
             (when target
               (log:info "Kernel ~a: ~(~a~) occupancy target ~a not applied (workgroup ~a)"
                         kname source target (or wg "not fixed at compile time")))
             (when (and wg (> wg *launch-bound-workgroup-threshold*) (not opted-out))
               (log:info "Kernel ~a: workgroup ~a is above ~a -> .maxntid ~a"
                         kname wg *launch-bound-workgroup-threshold* maxntid)
               (stamp "nvvm.maxntid" maxntid)))))))))

(defvar *tma-copy-multicast* (make-hash-table :test 'eq)
  "semantic-nvvm-tma-tile-copy node -> the cluster dims it should multicast across.
   Mirrors *tma-copy-ws-leader* (Endeavor 140), which exists for the same reason:
   the node struct cannot gain a slot from an overlay.")

(defun %gen-nvvm-cluster-barrier (builder)
  "Inline PTX: barrier.cluster.arrive; barrier.cluster.wait;

   The non-`.relaxed` form, deliberately: it carries release/acquire ordering, which is what
   publishes this workgroup's mbarrier initialisation to its peers.  The relaxed form would
   rendezvous without ordering and reintroduce the race it exists to close.

   Matches what NVIDIA's own cooperative_groups cluster_group::sync() emits (verified by
   compiling it with nvcc -arch=sm_90a -ptx; see 00-verification-findings.md Q2)."
  (%build-inline-asm-call builder (llvm-void-type) nil nil
                          "barrier.cluster.arrive; barrier.cluster.wait;" ""))

(defun %module-has-cluster-p ()
  "T if any kernel in the module being compiled declares a cluster of extent > 1.
   Gates the entry fence so a kernel without clusters emits byte-identical PTX."
  (let ((found nil))
    (maphash (lambda (k plist)
               (declare (ignore k))
               (let ((dims (getf plist :cluster-size)))
                 (when (and dims (> (reduce (function *) dims) 1))
                   (setf found t))))
             *kernel-dispatch-declarations*)
    found))

(defvar *signal-cluster-extent* (make-hash-table :test 'eq)
  "semantic-signal node -> cluster group extent, when its barrier is :mode :cluster.
   A side table because the struct cannot gain a slot from an overlay — the same pattern
   Endeavor 140 used for *tma-copy-ws-leader*.  Keyed by node identity, so a stale entry is
   unreachable from a fresh compile's nodes.")

(defun %gen-nvvm-mbarrier-arrive-cluster (builder peer-addr-i32)
  "Inline PTX: mbarrier.arrive.shared::cluster.b64 _, [$0];
   Arrives on a PEER workgroup's mbarrier.  The `.shared::cluster` scope is the whole point —
   plain `.shared` (or the llvm.nvvm.mbarrier.arrive.shared intrinsic) arrives LOCALLY, which
   would release a barrier nobody is waiting on."
  (%build-inline-asm-call builder (llvm-void-type)
                          (list (llvm-int32-type)) (list peer-addr-i32)
                          "mbarrier.arrive.shared::cluster.b64 _, [$0];" "r"))

(defvar *cluster-barrier-nodes* (make-hash-table :test 'eq)
  "semantic-make-async-barrier node -> cluster group extent, for scaling the mbarrier init
   count.  Side table because the struct cannot gain a slot from an overlay.")

(defun %gen-nvvm-mapa-shared-cluster (builder addr-i32 rank-i32)
  "Map a shared-memory address in THIS workgroup's view to the same offset in the workgroup with
   the given cluster rank, returning a shared-window u32 suitable for
   mbarrier.arrive.shared::cluster.

   The conversion through GENERIC is required, not incidental: `mapa` operates on generic
   addresses.  Handing it a raw shared-window offset silently yields an unmapped address, so the
   subsequent arrive lands on the CALLER'S OWN barrier -- the exact bug this fix repairs, caught
   on hardware as `Address 0x0 is not located in executing CTA`."
  (%build-inline-asm-call builder (llvm-int32-type)
                          (list (llvm-int32-type) (llvm-int32-type))
                          (list addr-i32 rank-i32)
                          (concatenate 'string
                            "{ .reg .b64 %gaddr; .reg .b64 %maddr; "
                            "cvt.u64.u32 %gaddr, $1; "
                            "cvta.shared.u64 %gaddr, %gaddr; "
                            "mapa.u64 %maddr, %gaddr, $2; "
                            "cvta.to.shared.u64 %maddr, %maddr; "
                            "cvt.u32.u64 $0, %maddr; }")
                          "=r,r,r"))

(defparameter *crisp-dynamic-smem-symbol* "__crisp_dynamic_smem"
  "Name of the external addrspace(3) symbol standing for the start of the kernel's DYNAMIC
   shared memory -- the LLVM spelling of CUDA's `extern __shared__`.  One per module.")

(defun %ptx-dynamic-smem-base (builder module)
  "i64 address of the EXECUTING CTA's dynamic shared-memory window.

   Declares (once per module) an external addrspace(3) symbol and ptrtoints it.  Because the
   symbol carries no initializer it stays a DECLARATION, which NVPTX emits as
   `.extern .shared .align 128 .b8 __crisp_dynamic_smem[]` -- resolved by the hardware to the
   executing CTA's own window, including the cluster rank bits.  Aligned to 128, which is what cp.async.bulk.tensor
   requires of a shared destination; the tensors themselves are packed from it by
   the hoister's layout."
  (let* ((i8   (llvm-int8-type))
         (ty   (crisp.llvm-bindings::llvm-array-type i8 0))
         (existing (crisp.llvm-bindings:llvm-get-named-global module *crisp-dynamic-smem-symbol*))
         (gv   (if (and existing (not (cffi:null-pointer-p existing)))
                   existing
                   (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace
                             module ty *crisp-dynamic-smem-symbol* 3)))
                     ;; NO initializer: that is what keeps it a declaration (.extern .shared).
                     ;; 128, not 16: cp.async.bulk.tensor requires a 128-BYTE aligned shared
                     ;; destination.  Q1a measured the window landing at 0x400 anyway, but that
                     ;; is an observation about one driver, not a guarantee -- declare it.
                     (crisp.llvm-bindings::llvm-set-alignment g 128)
                     (log:info "declared ~a (.extern .shared) for CTA-relative scratch"
                               *crisp-dynamic-smem-symbol*)
                     g))))
    (crisp.llvm-bindings:llvm-build-ptr-to-int builder gv (llvm-int64-type) "smem_window_base")))

(defun %gen-multicast-mask-value (builder module plan)
  "The i16 ctaMask for THIS workgroup's multicast group: PATTERN << (position on the
   non-group axes).  When every clustered axis is in the group -- the 1-D case -- there are no
   non-group axes, the shift vanishes and this folds back to the old compile-time constant."
  (let* ((i32     (llvm-int32-type))
         (i16     (llvm-int16-type))
         (dims    (getf plan :dims))
         (group   (getf plan :group-axes))
         (pattern (getf plan :pattern))
         (strides (%cluster-axis-strides dims))
         (shift   nil))
    (loop for d in dims
          for a from 0
          when (and (> d 1) (not (member a group)))
          do (let* ((c    (%ptx-read-warp-sreg builder module (%cluster-axis-sreg a)))
                    (term (llvm-build-mul builder c (llvm-const-int i32 (nth a strides) nil)
                                          "mc_shift_term")))
               (setf shift (if shift (llvm-build-add builder shift term "mc_shift") term))))
    (if (null shift)
        (llvm-const-int i16 pattern nil)
        (let* ((pat32 (llvm-const-int i32 pattern nil))
               (sh    (crisp.llvm-bindings::llvm-build-shl builder pat32 shift "mc_mask32")))
          (llvm-build-trunc builder sh i16 "mc_mask")))))


(defun %gen-multicast-leader-pred (builder module plan &optional rot-src)
  "True in exactly ONE workgroup per multicast group.

   With ROT-SRC (an i32 that advances once per pipeline stage -- in practice the mbarrier
   address) and a single-axis group, the issuing duty ROTATES: the CTA at position
   `rot-src mod extent` along the group axis issues this stage.  Over a ring of stages every
   member takes a turn, so no single CTA is a standing bottleneck.

   Without ROT-SRC, or for a multi-axis group, falls back to the original static leader (position
   0 on every group axis).  Both are correct; only the distribution of work differs."
  (let* ((i32   (llvm-int32-type))
         (dims  (getf plan :dims))
         (group (getf plan :group-axes))
         (live  (remove-if-not (lambda (a) (> (nth a dims) 1)) group)))
    (cond
      ;; ROTATING: one group axis, and a per-stage value to rotate on.
      ((and rot-src (= (length live) 1)
            (let ((e (nth (first live) dims))) (zerop (logand e (1- e)))))   ; power of two
       (let* ((a      (first live))
              (extent (nth a dims))
              (c      (%ptx-read-warp-sreg builder module (%cluster-axis-sreg a)))
              ;; mbarrier ring slots are 8 bytes apart, so >>3 counts stages.
              (stage  (crisp.llvm-bindings::llvm-build-l-shr
                       builder rot-src (llvm-const-int i32 3 nil) "mc_stage"))
              ;; AND, not a remainder: a cluster extent is always a power of two (2/4/8 are the
              ;; only portable values), so `mod extent` is `and (extent-1)` -- cheaper, and it
              ;; needs no URem binding, which the LLVM layer does not currently have.
              (turn   (crisp.llvm-bindings::llvm-build-and
                       builder stage (llvm-const-int i32 (1- extent) nil) "mc_turn")))
         (log:info "multicast: ROTATING issuer across ~a workgroups on cluster axis ~a" extent a)
         (llvm-build-icmp builder +llvm-int-eq+ c turn "mc_leader_rot")))
      (t
       (let ((pred nil))
         (loop for a in live
               do (let* ((c   (%ptx-read-warp-sreg builder module (%cluster-axis-sreg a)))
                         (is0 (llvm-build-icmp builder +llvm-int-eq+ c (llvm-const-int i32 0 nil)
                                               (format nil "mc_axis~a_is0" a))))
                    (setf pred (if pred (crisp.llvm-bindings::llvm-build-and builder pred is0 "mc_leader") is0))))
         (or pred (llvm-const-int (llvm-int1-type) 1 nil)))))))


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;


(defun get-or-create-di-type (crisp-type di-builder di-type-cache)
  "Gets a DIBasicType from a cache or creates it if it doesn't exist."
  (if crisp-type
      ;; It's a known, simple type.
      (or (gethash (crisp-type-name crisp-type) di-type-cache)
          (let* ((name-str (string-downcase (symbol-name (crisp-type-name crisp-type))))
                 (encoding (ecase (crisp-type-category crisp-type)
                             (:signed-int 5)     ; DW_ATE_signed
                             (:unsigned-int 7)   ; DW_ATE_unsigned
                             (:float 4)          ; DW_ATE_float
                             (:struct 7)         ; Fallback: unsigned blob
                             (:record 7)         ; Treat record as struct/unsigned
                             (:pointer 7)
                             (:device-vector 7)  ; SIMD vector: treat as unsigned blob
                             (:void (return-from get-or-create-di-type (cffi:null-pointer)))))
                 (di-type (llvm-di-builder-create-basic-type
                           di-builder name-str (length name-str)
                           (crisp-type-size crisp-type) encoding 0)))
            (setf (gethash (crisp-type-name crisp-type) di-type-cache) di-type)
            di-type))
      ;; It's an unknown or parameterized type. Create a placeholder.
      (or (gethash :unspecified di-type-cache)
          (let ((di-type (llvm-di-builder-create-basic-type di-builder "unspecified" (length "unspecified") 0 0 0)))
            (setf (gethash :unspecified di-type-cache) di-type)
            di-type))))


(defun generate-debug-info (di-builder di-compile-unit func fn-name fn-loc return-type param-nodes location-map)
  "Generates and attaches DWARF debug info for the function."
  (when di-builder
        (let ((di-type-cache (make-hash-table)))
          ;; File info
          (let* ((di-file (when di-compile-unit
                                (llvm-di-builder-create-file di-builder
                                                             "test.crisp" (length "test.crisp")
                                                             "/tmp/" (length "/tmp/"))))
                 (line-num (if location-map (or (gethash fn-loc location-map) 0) 0)))

            ;; Type info
            (let* ((di-return-type (get-or-create-di-type (gethash return-type *crisp-types*)
                                                          di-builder
                                                          di-type-cache))
                   (di-param-types (cons di-return-type
                                         (loop for param in param-nodes
                                               collect (get-or-create-di-type
                                                        (gethash (semantic-param-type param) *crisp-types*)
                                                        di-builder
                                                        di-type-cache)))))

              ;; Parameter array
              (let* ((di-param-array (let ((ptr (cffi:foreign-alloc :pointer :count (length di-param-types))))
                                       (loop for i from 0
                                             for type in di-param-types
                                             do (setf (cffi:mem-aref ptr :pointer i) type))
                                       ptr))
                     ;; Function type
                     (di-fn-type (llvm-di-builder-create-subroutine-type
                                  di-builder di-file di-param-array (length di-param-types) 0))
                     ;; Subprogram
                     (subprogram (llvm-di-builder-create-function
                                  di-builder di-compile-unit
                                  fn-name (length fn-name)
                                  fn-name (length fn-name)
                                  di-file line-num di-fn-type nil t 0 0 nil)))

                (llvm-set-subprogram func subprogram)
                subprogram))))))



(defun %ptx-entry-illegal-addrspace-p (as)
  "PTX kernel entry-point param pointers may not target shared (NVPTX
   addrspace 3) or local (NVPTX addrspace 5).  Both are per-block /
   per-thread state spaces with no addressable launch-time value, and
   the CUDA driver rejects any cubin whose entry sig declares such
   a pointer."
  (or (= as 3) (= as 5)))

(defun %ptx-entry-demote-type (ty)
  "If TY is a pointer in an illegal-for-PTX-entry addrspace, returns
   i64 (the demoted form Crisp passes at the kernel boundary).
   Otherwise returns TY unchanged."
  (if (and (llvm-type-kind-is-pointer? ty)
           (%ptx-entry-illegal-addrspace-p (llvm-get-pointer-address-space ty)))
      (progn
        (log:info "PTX kernel-entry demoter: replacing addrspace(~A) ptr with i64"
                  (llvm-get-pointer-address-space ty))
        (llvm-int64-type))
      ty))

(defun %verify-ptx-entry-expanded-types (expanded-types fn-name)
  "Walks an already-demoted EXPANDED-TYPES list and ERRORs if any entry
   is still an illegal-for-entry pointer (shared/local).  Called from
   inside CREATE-LLVM-FUNCTION-TYPE on the post-demotion list, so this
   should never fire in correct code — it's a belt-and-suspenders check
   for future regressions where a new pointer-producing path slips past
   %PTX-ENTRY-DEMOTE-TYPE.

   We check expanded LLVM types rather than walking the live func via
   llvm-count-params because we already have the list at the demotion
   site and there's no Crisp binding for LLVMCountParams (avoiding the
   need to plumb a new foreign binding through llvm-bindings-overlay)."
  (loop for ty in expanded-types
        for i from 0
        when (and (llvm-type-kind-is-pointer? ty)
                  (%ptx-entry-illegal-addrspace-p
                   (llvm-get-pointer-address-space ty)))
        ;; NOTE: the segments below are joined with CONCATENATE rather than FORMAT's
        ;; ~<newline> continuation directive.  This file is CRLF, so a trailing `~`
        ;; is followed by a Return, not a Newline, and FORMAT signals
        ;; "Unknown directive (character: Return)" -- masking this very diagnostic.
        ;; SBCL cannot catch that at compile time for ERROR (it does for FORMAT and
        ;; LOG:WARN, whose literal control strings go through FORMATTER).
        do (error (concatenate 'string
                               "PTX kernel-entry verifier: kernel '~A' expanded-param #~A is~%"
                               "a pointer in illegal addrspace ~A.  CUDA driver would~%"
                               "reject this kernel image (`.ptr .shared` / `.ptr .local`~%"
                               "are not legal on kernel entry).  This is a compiler bug —~%"
                               "%PTX-ENTRY-DEMOTE-TYPE should have caught it in~%"
                               "CREATE-LLVM-FUNCTION-TYPE.")
                  fn-name i (llvm-get-pointer-address-space ty))))

(defun %ptx-entry-restore-shared-ptrs-for-implode
    (builder components type-spec module is-entry-point)
  "Counterpart to the demoter: at the receive site, the kernel's LLVM param at a demoted slot
   is now an i64.  IMPLODE-VALUE expects a pointer in the original addrspace there, so
   inttoptr each demoted component back before packing.

   Endeavor 152 fix B: for addrspace 3 (SHARED) the incoming i64 is a byte OFFSET chosen by
   the hoister, not an address.  The executing CTA's dynamic shared-memory window base is
   added to it first, so the result is CTA-relative.  addrspace 5 (thread-local) is left
   exactly as it was -- it has no window base to speak of.
   Endeavour 226 step 4b: a scratch TENSOR's (vector / matrix / tensor) offset is ASSUMED to be a multiple of
   *226-shared-tensor-align* (every launcher lays them out so); a cell's is not."
  (if (and (eq *target-backend* :ptx) is-entry-point)
      (let ((expected-types (get-expanded-types type-spec module))
            (smem-base nil)
            (tensor-p (and (consp type-spec) (symbolp (first type-spec))
                           (member (symbol-name (first type-spec)) '("TENSOR" "VECTOR" "MATRIX")
                                   :test #'string-equal))))
        (loop for comp in components
              for exp-ty in expected-types
              collect (if (and (llvm-type-kind-is-pointer? exp-ty)
                               (%ptx-entry-illegal-addrspace-p
                                (llvm-get-pointer-address-space exp-ty)))
                          (let ((as (llvm-get-pointer-address-space exp-ty)))
                            (log:info "PTX kernel-entry receive: inttoptr i64 -> addrspace(~A) ptr" as)
                            (if (= as 3)
                                (let* ((base (or smem-base
                                                 (setf smem-base
                                                       (%ptx-dynamic-smem-base builder module))))
                                       (off  (if (and tensor-p *226-shared-tensor-align*)
                                                 (%226-assume-offset-aligned builder module comp
                                                                             *226-shared-tensor-align*)
                                                 comp))
                                       (abs  (llvm-build-add builder base off "smem_abs")))
                                  (log:debug "shared param is a hoister OFFSET; rebased on the CTA's window (type ~s, tensor ~a)"
                                             type-spec (and tensor-p t))
                                  (llvm-build-int-to-ptr builder abs exp-ty "demoted_param_to_ptr"))
                                (llvm-build-int-to-ptr builder comp exp-ty "demoted_param_to_ptr")))
                          comp)))
      components))



(defun initialize-function-parameters (builder func param-nodes module var-env
                                       &optional is-entry-point)
  "Allocates stack space and stores function parameters.
   When IS-ENTRY-POINT is non-NIL and *TARGET-BACKEND* is :PTX, restores
   any param components that the kernel-entry demoter swapped from
   shared/local pointer to i64 (see header comment in this overlay)."
    (let ((llvm-param-index 0))
      (loop for param-node in param-nodes
            for param-name = (semantic-param-name param-node)
            for type-spec = (semantic-param-type param-node)
            do
            (let* ((expanded-types (get-expanded-types type-spec module))
                   (num-expanded (length expanded-types))
                   (raw-components
                    (loop for i from 0 below num-expanded
                          for p = (llvm-get-param func (+ llvm-param-index i))
                          do (log:debug "llvm-get-param ~a -> ~a" (+ llvm-param-index i) p)
                          collect p))
                   (components
                    (%ptx-entry-restore-shared-ptrs-for-implode
                     builder raw-components type-spec module is-entry-point))
                   (imploded-val (implode-value builder components type-spec module))
                   (alloca (llvm-build-alloca builder (crisp-type-to-llvm-type type-spec module) (string-downcase param-name))))
              (log:info "imploded-val: ~a, alloca: ~a" imploded-val alloca)
              (unless imploded-val (error "imploded-val is NIL for type ~a" type-spec))
              (unless alloca (error "alloca is NIL for type ~a" type-spec))
              ;; Endeavour 219 (D-219-5): a bool KERNEL argument arrives as a 4-byte int the caller may
              ;; have set to any nonzero value (the launchers pass 42).  Normalize it to 0/1 here, once,
              ;; so inside Crisp a bool is always exactly 0 or 1.  Device functions need no such step:
              ;; their bool arguments come from Crisp code, which only makes 0/1.
              (when (and is-entry-point (%bool-type-p type-spec))
                (log:info "219: kernel bool parameter ~a normalized to 0/1 at entry" param-name)
                (setf imploded-val
                      (llvm-build-zext builder
                                       (llvm-build-icmp builder +llvm-int-ne+ imploded-val
                                                        (llvm-const-int (llvm-type-of imploded-val) 0 nil)
                                                        "bool_arg_nz")
                                       (llvm-type-of imploded-val) "bool_arg")))
              (llvm-build-store builder imploded-val alloca)
              (setf (gethash param-name var-env) alloca)
              (incf llvm-param-index num-expanded)))))

;; Patch to add SPIR-V kernel metadata functions to codegen.lisp
;; Insert BEFORE the line: (defun generate-function-prototype

(defun %apply-denormal-attribute (func module)
  "Endeavor 126: stamp the `denormal-fp-math` (and `-f32`) function attribute on FUNC
   per *denormal-handling* — :ftz -> \"preserve-sign,preserve-sign\" (flush subnormals),
   :preserve -> \"ieee,ieee\" (strict IEEE). NVPTX honours these directly; the SPIR-V
   DenormFlushToZero execution mode is emitted separately. Applied to every function."
  (let* ((val (if (eq *denormal-handling* :ftz) "preserve-sign,preserve-sign" "ieee,ieee"))
         (ctx (llvm-get-module-context module)))
    (dolist (key '("denormal-fp-math" "denormal-fp-math-f32"))
      (let ((attr (llvm-create-string-attribute ctx key (length key) val (length val))))
        (llvm-add-attribute-at-index func +llvm-attribute-function-index+ attr)))))

(defun %emit-spirv-denorm-execution-mode (func module)
  "Endeavor 126: emit an !spirv.ExecutionMode metadata entry on kernel FUNC so the
   LLVM->SPIR-V translator emits DenormFlushToZero (4460, :ftz) or DenormPreserve
   (4459, :preserve) at width 32. The `denormal-fp-math` attribute alone does NOT
   reach SPIR-V (verified 2026-07-01), so this is required for the choice to take
   effect on the SPV/L0 path. Per-entry-point; SPV target only."
  (let* ((ctx (llvm-get-module-context module))
         (mode-id (if (eq *denormal-handling* :ftz) 4460 4459))
         (i32 (llvm-int32-type))
         (func-md  (llvm-value-as-metadata func))
         (mode-md  (llvm-value-as-metadata (llvm-const-int i32 mode-id 0)))
         (width-md (llvm-value-as-metadata (llvm-const-int i32 32 0))))
    (cffi:with-foreign-object (arr :pointer 3)
      (setf (cffi:mem-aref arr :pointer 0) func-md
            (cffi:mem-aref arr :pointer 1) mode-md
            (cffi:mem-aref arr :pointer 2) width-md)
      (let* ((node (llvm-md-node-in-context2 ctx arr 3))
             (node-val (crisp.llvm-bindings::llvm-metadata-as-value ctx node)))
        (llvm-add-named-metadata-operand module "spirv.ExecutionMode" node-val)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 192 (cache hints) -- per-entry-point cache-hint table (LLVM param index -> hint + read-only)
;;;; See tests/spec/192-cache-hints/cache-hints.md.
;;;; ----------------------------------------------------------------------

;; src/codegen.lisp
(defvar *kernel-cache-hint-table* (make-hash-table :test 'equal)
  "Endeavour 192.  LLVM entry-point name (string) -> list of
   (PHYSICAL-PARAM-INDEX INTENT PREFETCH READONLY-P), one entry per storage-handle POINTER
   parameter that carries a :cache hint and/or is read-only (read-only-ness lets the post-opt pass
   re-apply !invariant.load, which -O3 drops on lane-accessed vector loads -- BUG 134).
   Written by ensure-opencl-kernel-metadata for every entry point (an empty list overwrites a
   stale entry); read by %apply-cache-hints-to-ll.")

;; src/codegen.lisp
(defun %171-check-kernel-name (name)
  "BUG 171 (endeavour 234).  A KERNEL's name is host-visible -- the .metacrisp, both hoisters, the C API
   and crisp_gpu look the entry point up by it -- so it is not escaped like a function's: a kernel name
   with punctuation other than - and ~ is refused, naming it, on every target."
  (let ((s (symbol-name name)))
    (unless (every (lambda (c) (or (alphanumericp c) (member c '(#\- #\~ #\_)))) s)
      (error 'crisp-compiler-error
             :message (format nil "Kernel name ~(~a~) has the character ~s, which a kernel name cannot have: the host looks kernels up by name.  Use letters, digits, - and _ (a def-function or def-grid-function may use any Lisp name)"
                              s (find-if-not (lambda (c) (or (alphanumericp c) (member c '(#\- #\~ #\_)))) s))))))

(defun %kernel-llvm-name (semantic-function)
  "Endeavour 192.  The LLVM function name generate-function-prototype gives an ENTRY POINT."
  (%171-llvm-symbol-name (symbol-name (semantic-function-name semantic-function))))

;; src/codegen.lisp
(defun %compute-kernel-cache-hints (semantic-function &optional module)
  "Endeavour 192.  The *KERNEL-CACHE-HINT-TABLE* entries for SEMANTIC-FUNCTION (an entry point).

   Physical parameters are the flattened handle fields (INPUT_PTR INPUT_BYTE_SIZE ...); the
   POINTER field <NAME>_PTR is matched to the declared parameter NAME in
   *KERNEL-DECLARED-SIGNATURES*, whose types are the declared (alias or raw) specs.  Each semantic
   parameter's LLVM width is (length (get-expanded-types TYPE MODULE)) -- the same expansion
   create-llvm-function-type performs -- so the recorded index is the LLVM parameter's position even
   when struct-typed nodes (implicit scratch tiles) precede it.  Without MODULE every node counts 1.

   Adjoints inherit nothing: in a *_GRAD kernel a parameter P_GRAD whose P is also declared is a
   gradient (shadow) buffer -- its access pattern is not the forward pass's, so it gets no hint
   even though it is declared with the same alias type (decision 2026-10-23)."
  (let* ((fn-name  (semantic-function-name semantic-function))
         (declared (remove-if (lambda (p) (string= (symbol-name (car p)) "&OUT"))
                              (gethash fn-name *kernel-declared-signatures*)))
         (names    (mapcar (lambda (p) (symbol-name (car p))) declared))
         (grad-p   (alexandria:ends-with-subseq "_GRAD" (symbol-name fn-name)))
         (readonly (ignore-errors (%collect-readonly-tensor-param-syms semantic-function)))
         (phys     0)
         (entries  '()))
    (dolist (node (semantic-function-param-list semantic-function))
      (let ((pname (symbol-name (semantic-param-name node)))
            (width (or (and module
                            (ignore-errors (length (get-expanded-types (semantic-param-type node) module))))
                       1)))
        (when (alexandria:ends-with-subseq "_PTR" pname)
          (let* ((logical (subseq pname 0 (- (length pname) 4)))
                 (decl    (find logical declared :key (lambda (p) (symbol-name (car p)))
                                                 :test #'string=)))
            (when decl
              (let* ((adjoint-p (and grad-p
                                     (alexandria:ends-with-subseq "_GRAD" logical)
                                     (member (subseq logical 0 (- (length logical) 5)) names
                                             :test #'string=)))
                     (hint (unless adjoint-p (%cache-hint-of-type (cdr decl))))
                     (ro   (and (hash-table-p readonly) (gethash (car decl) readonly) t)))
                (when adjoint-p
                  (log:debug "192: ~a: ~a is an adjoint -- no cache hint" fn-name logical))
                (when (or hint ro)
                  (push (list phys (first hint) (second hint) ro) entries))))))
        (incf phys width)))
    (nreverse entries)))

(defconstant +210-tensor-map-bytes+ 128
  "Endeavour 210.  sizeof(CUtensorMap): struct { alignas(64) cuuint64_t opaque[16]; }.")

(defconstant +210-tensor-map-align+ 64
  "Endeavour 210.  alignof(CUtensorMap).")

(defun %210-mark-grid-constant-tensor-maps (func semantic-function module)
  "Endeavour 210.  On PTX, give every TMA descriptor parameter of the kernel FUNC the by-value
   __grid_constant__ ABI: `byval([128 x i8]) align 64` on the parameter, and one
   !nvvm.annotations entry !{ptr @k, !\"grid_constant\", !{i32 i1, i32 i2 ...}} naming them
   (1-based parameter positions, as clang emits it).

   A parameter's LLVM position is counted the way %compute-kernel-cache-hints counts it -- each
   semantic parameter is (length (get-expanded-types TYPE MODULE)) LLVM parameters wide -- and the
   parameter found there must be a pointer, or this ERRORS: a descriptor marked at the wrong
   position would be a silently wrong launch ABI.  Not an entry point, or not PTX: nothing."
  (when (and (eq *target-backend* :ptx) (semantic-function-is-entry-point semantic-function))
    (let ((phys 0) (positions '()))
      (dolist (node (semantic-function-param-list semantic-function))
        (let* ((type  (semantic-param-type node))
               (width (or (ignore-errors (length (get-expanded-types type module))) 1)))
          (when (%210-tensor-map-spec-p type)
            (push (cons phys (semantic-param-name node)) positions))
          (incf phys width)))
      (when positions
        (setf positions (nreverse positions))
        (let* ((ctx      (llvm-get-module-context module))
               (i32      (llvm-int32-type))
               (byval-k  (crisp.llvm-bindings::llvm-get-enum-attribute-kind-for-name "byval" 5))
               (align-k  (crisp.llvm-bindings::llvm-get-enum-attribute-kind-for-name "align" 5))
               (map-type (llvm-array-type (llvm-int8-type) +210-tensor-map-bytes+))
               (n        (length positions)))
          (dolist (pos positions)
            (let* ((index (car pos))
                   (param (llvm-get-param func index)))
              (unless (and param (not (cffi:null-pointer-p param))
                           (crisp.llvm-bindings::llvm-type-kind-is-pointer? (llvm-type-of param)))
                (error "Endeavour 210: TMA descriptor ~a of kernel ~a should be LLVM parameter ~a, but that parameter is not a pointer -- the by-value ABI would be wrong."
                       (cdr pos) (semantic-function-name semantic-function) index))
              (llvm-add-attribute-at-index
               func (1+ index) (crisp.llvm-bindings::llvm-create-type-attribute ctx byval-k map-type))
              (llvm-add-attribute-at-index
               func (1+ index) (crisp.llvm-bindings::llvm-create-enum-attribute ctx align-k
                                                                                 +210-tensor-map-align+))
              (log:info "210: kernel ~a: TMA descriptor ~a = parameter ~a, by value (__grid_constant__)"
                        (semantic-function-name semantic-function) (cdr pos) index)))
          (cffi:with-foreign-objects ((idx-arr :pointer n) (entry :pointer 3))
            (loop for pos in positions for k from 0
                  do (setf (cffi:mem-aref idx-arr :pointer k)
                           (llvm-value-as-metadata (llvm-const-int i32 (1+ (car pos)) 0))))
            (let ((key "grid_constant"))
              (setf (cffi:mem-aref entry :pointer 0) (llvm-value-as-metadata func)
                    (cffi:mem-aref entry :pointer 1) (crisp.llvm-bindings::llvm-md-string-in-context2 ctx key (length key))
                    (cffi:mem-aref entry :pointer 2) (llvm-md-node-in-context2 ctx idx-arr n)))
            (llvm-add-named-metadata-operand
             module "nvvm.annotations"
             (crisp.llvm-bindings::llvm-metadata-as-value ctx (llvm-md-node-in-context2 ctx entry 3)))))))))

(defun ensure-opencl-kernel-metadata-base (func semantic-function module)
  "Marks a function as a SPIR-V/PTX kernel if it's an entry point.
   Sets the appropriate calling convention (76 for SPIR-V, 71 for PTX).
   Endeavor 126: also stamps the denormal-fp-math attribute (all functions).
   Endeavor 152: stamps cluster dimensions on capable PTX entry points, and records
   the EFFECTIVE extent (warning on degrade) for every entry point on every backend.
   Endeavour 156: pins the SPIR-V subgroup size to the profile's :simd-width.

   NOTE: Kernel argument metadata (address space, access qualifiers, etc.) is added
   as text during IR printing for SPIR-V.
   Endeavour 192: also records the entry point's cache-hint table (*KERNEL-CACHE-HINT-TABLE*),
   indexed by LLVM parameter position, for the post-opt pass (%apply-cache-hints-to-ll).

   Endeavour 210: ensure-opencl-kernel-metadata (below) runs this, then gives the kernel's TMA
   descriptor parameters the by-value __grid_constant__ ABI."
  ;; Endeavour 192: record this entry point's cache-hint table for the post-opt pass.
  (when (semantic-function-is-entry-point semantic-function)
    (let ((entries (%compute-kernel-cache-hints semantic-function module))
          (name (%kernel-llvm-name semantic-function)))
      (setf (gethash name *kernel-cache-hint-table*) entries)
      (when entries
        (log:info "192: ~a cache-hint table (index intent prefetch readonly): ~s" name entries))))
  (%apply-denormal-attribute func module)
  (when (semantic-function-is-entry-point semantic-function)
        (log:info "Marking function ~a as Kernel for backend ~a"
                  (semantic-function-name semantic-function) *target-backend*)
        ;; Endeavour 190 (BUG 066 on PTX): a _GRAD kernel inherits its forward kernel's launch
        ;; geometry on EVERY backend.  It used to happen only inside the SPIR-V subgroup emitter
        ;; below, so on PTX every gradient kernel's .metacrisp carried no global/local size and a
        ;; caller had to guess.  Measured before the change: the PTX of all 903 specs that compile
        ;; with --differentiate is byte-identical; only the metadata of 379 _grad kernels changes.
        ;; (The SPIR-V call below stays -- the inherit only fills a missing entry, so it is a no-op.)
        (%173-ensure-grad-dispatch-decls semantic-function)

        (case *target-backend*
          (:spirv
           ;; calling convention spir_kernel (76)
           (llvm-set-function-call-conv func 76)
           ;; Endeavor 126: denormal handling reaches SPIR-V only via an execution mode.
           (%emit-spirv-denorm-execution-mode func module)
           ;; Endeavour 156 Phase 0: so does the subgroup size, and for the same reason --
           ;; the function attribute does not survive the translator.
           (%emit-spirv-subgroup-size-execution-mode func module semantic-function))
          (:ptx
           ;; Use ptx_kernel calling convention (71) so llc emits .entry
           ;; If this crashes on Windows, we will need to revisit nvvm attributes.
           (log:info "Setting CC 71 (ptx_kernel) for function ~a" (semantic-function-name semantic-function))
           (llvm-set-function-call-conv func 71))
          (t
           ;; Default to C calling convention (0) for generic/unknown
           (log:warn "Using default CC (0) for kernel in backend ~a" *target-backend*)
           (llvm-set-function-call-conv func 0)))

        ;; Endeavor 152: OUTSIDE the case on purpose.  This must run for every entry
        ;; point on every backend -- it is what records the effective cluster extent
        ;; and warns when a declared cluster could not be formed.  Gating it per
        ;; backend is what let the SPIR-V degrade go silent.
        (%apply-cluster-dims-attribute func semantic-function module)
        ;; Endeavour 182: launch bounds for the kernel's occupancy target (PTX only; a no-op elsewhere).
        (%apply-occupancy-bound func (semantic-function-name semantic-function) module))

  (unless (semantic-function-is-entry-point semantic-function)
    (case *target-backend*
      (:spirv
       ;; Use SPIR_FUNC (75) for non-kernel functions
       (llvm-set-function-call-conv func 75)))))

(defun ensure-opencl-kernel-metadata (func semantic-function module)
  "Endeavour 210 overlay wrapper: the original, then the by-value __grid_constant__ ABI for the
   kernel's TMA descriptor parameters (%210-mark-grid-constant-tensor-maps)."
  (multiple-value-prog1 (ensure-opencl-kernel-metadata-base func semantic-function module)
    (%210-mark-grid-constant-tensor-maps func semantic-function module)))

(defun %check-existing-function (existing fn-name di-builder di-compile-unit func crisp-return-type param-nodes location-map fn-loc module fn-type)
  "Helper: Handles redefinition or forward declaration of existing functions."
  (declare (ignore func))
  (cond
   ;; Case 1: Redefinition (Function has a body already). We must Replace it.
   ((> (llvm-count-basic-blocks existing) 0)
     (log:warn "Redefining function ~a (replacing existing definition)." fn-name)
     (llvm-delete-function existing)
     (let ((new-func (llvm-add-function module fn-name fn-type)))
       (let ((di-subprogram (generate-debug-info di-builder di-compile-unit new-func fn-name fn-loc crisp-return-type param-nodes location-map)))
         (values new-func di-subprogram))))

   ;; Case 2: Forward Declaration (Function has no body). Reuse it.
   (t
     (values existing nil)))) ; TODO: Debug info for definition of forward decl?

(defun %create-new-function (fn-name fn-type module di-builder di-compile-unit crisp-return-type param-nodes location-map fn-loc)
  "Helper: Creates a new function and its debug info."
  (let ((func (llvm-add-function module fn-name fn-type)))
    (let ((di-subprogram (generate-debug-info di-builder di-compile-unit func fn-name fn-loc crisp-return-type param-nodes location-map)))
      (values func di-subprogram))))


(defun generate-function-prototype (semantic-function module di-builder di-compile-unit location-map)
  "Generates the LLVM function prototype and debug info.
   For PTX entry points, threads IS-ENTRY-POINT and FN-NAME into
   CREATE-LLVM-FUNCTION-TYPE so shared/local pointer params get demoted
   to i64 at the kernel boundary, and the post-demotion verifier can
   error with the kernel name (see header comment).
   Endeavour 193: a non-entry function that may die gets the trailing die-flag parameter."
  (let* ((return-types (semantic-function-return-type semantic-function))
         (crisp-return-type (first return-types))
         (base-name (semantic-function-name semantic-function))
         (is-entry-point (semantic-function-is-entry-point semantic-function))

         (mangled-name (if is-entry-point
                           (string-downcase (symbol-name base-name))
                           (let ((param-type-specs (mapcar #'semantic-param-type (semantic-function-param-list semantic-function))))
                             (format nil "~a~{_~a~}" base-name (mapcar #'mangle-type-spec param-type-specs)))))

         (fn-name (progn
                    (when is-entry-point (%171-check-kernel-name base-name))
                    (%171-llvm-symbol-name mangled-name)))
         (fn-loc (semantic-function-source-location semantic-function))
         (param-nodes (semantic-function-param-list semantic-function))
         (fn-type (create-llvm-function-type module return-types param-nodes is-entry-point fn-name)))

    (when (and (not is-entry-point) (%193-may-die-p base-name))
      (log:info "193: ~a may die -- adding the die-flag parameter" fn-name)
      (setf fn-type (%193-append-flag-param fn-type)))

    (log:info "llvm-add-function: ~a Module: ~a" fn-name module)

    (setf *cached-int32-type* (llvm-int32-type))
    (setf *cached-int64-type* (llvm-int64-type))
    (log:debug "Cached INT32 (Global): ~a" *cached-int32-type*)

    ;; BUG 201 (endeavour 224): a struct / record return on PTX is GENERATED.  It used to return early
    ;; here ("unsupported", 2026-01-17) while the call was still emitted -- the module declared the
    ;; function and never defined it, and ptxas refused it (unresolved extern).  LLVM 21 NVPTX
    ;; returns an aggregate through .param retval (checked with ptxas, sm_90a).
    (when (eq *target-backend* :ptx)
          (let ((type-obj (gethash crisp-return-type *crisp-types*)))
            (when (and type-obj (member (crisp-type-category type-obj) '(:struct :record)))
                  (log:debug "201: ~a returns a ~(~a~) on PTX -- generated" fn-name (crisp-type-category type-obj)))))

    (let ((existing (llvm-get-named-function module fn-name)))
      (if (and existing (not (cffi:null-pointer-p existing)))
          (%check-existing-function existing fn-name di-builder di-compile-unit
                                    (llvm-add-function module fn-name fn-type)
                                    crisp-return-type param-nodes location-map fn-loc module fn-type)
          (%create-new-function fn-name fn-type module di-builder di-compile-unit
                                crisp-return-type param-nodes location-map fn-loc)))))




;; Convention: when a def-kernel signature has an &out parameter, any
;; tensor parameter declared BEFORE &out (positional, &optional, or &key)
;; is treated as read-only.  Indexed reads via (~ T i) on such a tensor
;; get the LLVM `!invariant.load !{}` metadata, which NVPTX lowers to
;; `ld.global.nc.f32` — the non-coherent / texture-cache load path.
;; Hand-written CUDA gets this via `const float* __restrict__`.
;;
;; Documented limitations:
;;
;;   1. Kernels with no &out parameter are skipped (no read-only inference
;;      possible — kernel may write back through any of its params).
;;
;;   2. Only direct references `(~ paramsym i)` are detected.  Aliased
;;      references such as `(let ((x input)) (~ x i))` lose the optimisation
;;      — we conservatively don't propagate the read-only property through
;;      let-bindings or function calls.  No miscompile risk: missing the
;;      metadata is always safe, just slower.
;;
;;   3. Only tensor params benefit.  Cells written via `atomic-add!`
;;      would be miscompiled if marked, so we exclude them entirely.
;;
;; AD compatibility: under --differentiate, the backward kernel rebuilds
;; its param-list with the input/output split inverted (forward inputs
;; become _GRAD outputs and vice versa).  The same rule applies: any
;; tensor that's :in in the backward kernel can be marked read-only.

(defparameter *kernel-readonly-tensor-syms* nil
  "Hash-table set of kernel-param symbols whose indexed loads should be
   marked with !invariant.load metadata.  Bound by generate-function-body
   around the body codegen loop; read by the semantic-aref tensor case.
   NIL means no read-only inference applies (kernel has no &out, or non-
   kernel function).")

(defun %collect-readonly-tensor-param-syms (semantic-function)
  "Looks up SEMANTIC-FUNCTION's high-level (pre-flatten) declared
   signature in *KERNEL-DECLARED-SIGNATURES* and returns a hash-table
   of param symbols whose tensor reads can be marked invariant, or NIL
   if the convention doesn't apply.

   The convention applies iff the kernel's declared params include &OUT.
   Every param BEFORE the &OUT marker that is also a float or integer
   tensor goes into the returned set.

   Returns NIL when:
     - The function isn't a registered kernel (no entry in
       *KERNEL-DECLARED-SIGNATURES*).  Helper functions, accessors, and
       internally-generated functions all fall here — safe default.
     - The declared signature contains no &OUT marker (kernel may write
       through any param; no read-only inference possible).
     - No qualifying tensor params remain after filtering.

   Declared signature shape: a list of (PARAM-NAME . TYPE-SPEC) pairs,
   except &OUT itself which appears as (&OUT . &OUT)."
  (let* ((fn-name  (semantic-function-name semantic-function))
         (declared (gethash fn-name *kernel-declared-signatures*)))
    (when declared
      (let ((out-pos (position-if
                      (lambda (entry)
                        (and (consp entry)
                             (symbolp (car entry))
                             (string-equal (symbol-name (car entry)) "&OUT")))
                      declared)))
        (when out-pos
          (let ((ht (make-hash-table :test 'eq)))
            (loop for entry in declared
                  for i from 0
                  while (< i out-pos)
                  when (and (consp entry)
                            (symbolp (car entry))
                            (let ((t-spec (cdr entry)))
                              (or (crisp.compiler::%crisp-float-tensor-type-p t-spec)
                                  (crisp.compiler::%crisp-integer-tensor-type-p t-spec))))
                  do (setf (gethash (car entry) ht) t))
            (when (> (hash-table-count ht) 0) ht)))))))

(defun %attach-invariant-load (loaded-inst module)
  "Attach `!invariant.load !{}` metadata to the LLVM load instruction
   LOADED-INST.  The empty MD node is the LLVM convention for the
   invariant.load assertion.  NVPTX lowers `load` + `!invariant.load`
   to `ld.global.nc.f32` (texture-cache / non-coherent path).

   Note: LLVMMDNodeInContext2 returns an LLVMMetadataRef; LLVMSetMetadata
   expects an LLVMValueRef.  We wrap via LLVMMetadataAsValue."
  (let* ((ctx       (crisp.llvm-bindings::llvm-get-module-context module))
         (kind-name "invariant.load")
         (kind-id   (crisp.llvm-bindings::llvm-get-md-kind-id-in-context
                     ctx kind-name (length kind-name)))
         (empty-md-ref (crisp.llvm-bindings::llvm-md-node-in-context2
                        ctx (cffi:null-pointer) 0))
         (empty-md-val (crisp.llvm-bindings::llvm-metadata-as-value
                        ctx empty-md-ref)))
    (crisp.llvm-bindings::llvm-set-metadata loaded-inst kind-id empty-md-val)))

(defun %array-node-readonly-tensor-param-p (array-node)
  "Returns T if ARRAY-NODE is a direct reference (semantic-var-read)
   to a symbol in *KERNEL-READONLY-TENSOR-SYMS*: a read-only kernel-param
   tensor, or (endeavour 186) a let-bound view of one -- see
   %readonly-syms-after-binding.  Other aliases (function-call results,
   ...) return NIL — they degrade gracefully to a plain load."
  (and *kernel-readonly-tensor-syms*
       (semantic-var-read-p array-node)
       (gethash (semantic-var-read-name array-node)
                *kernel-readonly-tensor-syms*)))

(defun %kernel-entry-reassembly-p (name node)
  "Endeavour 186: T if NODE is the kernel-entry reassembly of tensor parameter NAME -- a struct
   construction that reads NAME's own exploded pointer, the variable NAME_PTR, somewhere in its
   (possibly nested, possibly cast) field values.  A user's (let ((A ...)) ..) builds no such struct, so it shadows."
  (let ((ptr-name (format nil "~a_PTR" (symbol-name name))))
    (labels ((reads-ptr-p (n)
               (cond ((semantic-var-read-p n)
                      (string= (symbol-name (semantic-var-read-name n)) ptr-name))
                     ((semantic-struct-construction-p n)
                      (some #'reads-ptr-p (semantic-struct-construction-args n)))
                     ;; the storage field holds the pointer through a value cast
                     ((semantic-cast-p n) (reads-ptr-p (semantic-cast-arg n)))
                     (t nil))))
      (let ((result (and (semantic-struct-construction-p node) (reads-ptr-p node) t)))
        (log:debug "186: kernel-entry reassembly check ~a (~a): ~a" name (type-of node) result)
        result))))

(defun %readonly-syms-after-binding (syms binding)
  "Endeavour 186 (BUG 125): the read-only set SYMS as it stands after the let BINDING (NAME . NODE).

   A view (make-vector / make-matrix / make-tensor / make-cell) only re-describes the bytes of its
   source, so a view of a read-only tensor is read-only too and its loads earn !invariant.load --
   before 186 a float4 view of a read-only input loaded with ld.global.v4, not ld.global.nc.v4.
   A view of such a view chains, because the inner view's name is then in the set; so does a plain
   alias (let ((v2 v)) ..) of a name in the set.

   Any OTHER binding of a name in the set shadows it, and is removed: the body's reads of that name
   are no longer reads of the read-only tensor.  SYMS is never mutated (it is the enclosing scope's
   set); a changed set is a copy, which the caller binds for the let body only."
  (let ((name (car binding))
        (node (cdr binding)))
    (cond
      ((null syms) nil)
      ((or (and (semantic-make-view-p node)
                (%array-node-readonly-tensor-param-p (semantic-make-view-source-node node)))
           ;; a plain alias, (let ((v2 v)) ..), as loop macros bind their array gensyms
           (%array-node-readonly-tensor-param-p node))
       (log:debug "186: let-bound view/alias ~a of a read-only tensor is read-only" name)
       (let ((copy (alexandria:copy-hash-table syms)))
         (setf (gethash name copy) t)
         copy))
      ((and (gethash name syms) (%kernel-entry-reassembly-p name node))
       ;; Kernel entry explodes a tensor param into (NAME_PTR NAME_BYTE_SIZE ...) and re-binds NAME to
       ;; the struct built from them: the SAME tensor, and the binding the read-only set was named for.
       (log:debug "186: let binding ~a is the kernel-entry reassembly of a read-only tensor" name)
       syms)
      ((gethash name syms)
       (log:debug "186: let binding ~a shadows a read-only tensor (node ~a)" name (type-of node))
       (let ((copy (alexandria:copy-hash-table syms)))
         (remhash name copy)
         copy))
      (t syms))))


(defvar *217-ring-counters* nil
  "F-217-2.  Bound per function by generate-function-body: ring symbol -> the i32 alloca holding that
   ring's committed-not-yet-awaited cp.async group count.")

(defun generate-function-body-base (semantic-function func di-subprogram builder module di-builder location-map)
  "Generates the body of the function.
   Threads IS-ENTRY-POINT into INITIALIZE-FUNCTION-PARAMETERS so the
   PTX kernel-entry receive site can inttoptr demoted i64 params back
   to their original-addrspace pointer.
   Binds *kernel-readonly-tensor-syms* around the body codegen so the
   semantic-aref tensor case can attach !invariant.load to direct
   reads of read-only kernel-param tensors.

   F-217-2: generate-function-body (below) gives each function a fresh ring-counter table."
  (let ((entry-block (llvm-append-basic-block func "entry"))
        (var-env (make-hash-table))
        (param-nodes (semantic-function-param-list semantic-function))
        (return-types (semantic-function-return-type semantic-function))
        (is-entry-point (semantic-function-is-entry-point semantic-function))
        ;; Endeavour 193: the thread's die flag, set up below for a function that may die.
        (*die-flag-ptr* nil))

    (log:debug "Positioning builder at entry block...")
    (llvm-position-builder-at-end builder entry-block)

    (initialize-function-parameters builder func param-nodes module var-env is-entry-point)

    ;; Endeavour 208: a kernel with tcgen05 accumulators allocates its tensor memory here.
    (when is-entry-point
      (%208-emit-tmem-prologue builder module (semantic-function-name semantic-function)))

    ;; Endeavour 193: a function that may die gets the thread's die flag -- a kernel allocates and zeroes
    ;; it, a callee receives it as its trailing (LLVM-only) parameter.
    (when (%193-may-die-p (semantic-function-name semantic-function))
      (setf *die-flag-ptr*
            (if is-entry-point
                (let ((a (llvm-build-alloca builder (llvm-int32-type) "die_flag")))
                  (llvm-build-store builder (llvm-const-int (llvm-int32-type) 0 0) a)
                  a)
                (llvm-get-param func (1- (llvm-count-params func)))))
      (log:debug "193: die flag bound for ~a" (semantic-function-name semantic-function)))

    (let ((*kernel-readonly-tensor-syms*
           (%collect-readonly-tensor-param-syms semantic-function)))
      (when *kernel-readonly-tensor-syms*
        (log:debug "Read-only tensor params for kernel ~a: ~a"
                   (semantic-function-name semantic-function)
                   (loop for k being the hash-keys of *kernel-readonly-tensor-syms*
                         collect k)))

      (let* ((body-nodes (semantic-function-body semantic-function))
             (is-void-return (or (null return-types)
                                 (equal return-types '(nil))
                                 (and (consp return-types) (symbolp (first return-types)) (string-equal (first return-types) "VOID"))))
             (last-val nil)
             (last-loc nil))
        (dolist (node body-nodes)
          (multiple-value-bind (val loc)
              (generate-expression-ir builder module var-env di-builder di-subprogram location-map node)
            (setf last-val val)
            (setf last-loc loc)))

        ;; BUG 050: a CTA must not LEAVE its cluster while a peer may still be writing into
        ;; its shared memory.  With multicast that is exactly what happens -- the group leader
        ;; issues a copy whose destination is every member's SMEM -- so a member that finishes
        ;; its tiles and returns early can be written into after it is gone.  CUDA requires a
        ;; cluster sync before exit for precisely this reason.
        ;;
        ;; The existing fences are emitted at BARRIER CONSTRUCTION, i.e. in the prologue; there
        ;; was none before `ret`.  The failure is therefore a RACE, and shape-dependent: a narrow
        ;; output tile means less work per workgroup, which widens the window in which one member
        ;; can exit while peers are still streaming.  It reproduced as `unspecified launch
        ;; failure` at a 64x32 tile and vanished under compute-sanitizer, whose serialisation
        ;; closes the window -- the signature of a race rather than a bad address.
        ;; ARCH-GATED, and this was missed on the first cut: %module-has-cluster-p reports what
        ;; the SOURCE declared, not what codegen could build.  On a pre-Hopper target the cluster
        ;; is degraded to extent 1 (%apply-cluster-dims-attribute) and no .reqnctapercluster is
        ;; emitted -- but the fence was still emitted, putting a `barrier.cluster` instruction in
        ;; a module whose target has no clusters.  A degraded cluster needs no exit fence anyway:
        ;; with one workgroup per cluster there is no peer that could still be writing.
        ;; Endeavour 208: ...and frees it before ret.
        (when is-entry-point
          (%208-emit-tmem-epilogue builder module (semantic-function-name semantic-function)))
        (when (and (eq *target-backend* :ptx) is-entry-point (%module-has-cluster-p)
                   (%arch-supports-clusters-p (or *ir-target-arch* :sm_80)))
          (log:info "cluster kernel: emitting exit fence before ret (BUG 050)")
          (%gen-nvvm-cluster-barrier builder))
        (let ((ret-inst (if is-void-return
                            (llvm-build-ret-void builder)
                            (let* ((ret-type-spec (first return-types))
                                   (expected-type (crisp-type-to-llvm-type ret-type-spec module))
                                   (actual-type (llvm-type-of last-val)))
                              (if (and (llvm-type-kind-is-pointer? actual-type)
                                       (not (llvm-type-kind-is-pointer? expected-type)))
                                  (llvm-build-ret builder (llvm-build-load2 builder expected-type last-val "ret_val"))
                                  (llvm-build-ret builder last-val))))))
          (when last-loc (llvm-instruction-set-debug-loc ret-inst last-loc)))))))

(defun generate-function-body (semantic-function func di-subprogram builder module di-builder location-map)
  "F-217-2 wrapper: a fresh ring-counter table per function, so a counter alloca never outlives its
   function.  See the original for everything else."
  (let ((*217-ring-counters* (make-hash-table :test 'eq)))
    (generate-function-body-base
             semantic-function func di-subprogram builder module di-builder location-map)))

(defun %lookup-field-physical-index (struct-def field-name-str)
  "Returns the physical (LLVM struct) index of a field identified by
   FIELD-NAME-STR, using string-equal so package differences don't matter.
   Returns NIL if not found."
  (let ((result nil))
    (maphash (lambda (k v)
               (when (string-equal (symbol-name k) field-name-str)
                 (setf result v)))
             (crisp-struct-definition-field-indices struct-def))
    result))

;;;; ============================================================
;;;; Bug 029 fix: %try-inline-struct-array-field-ptr — use the
;;;; addrspace(1) global pointer returned by the inner generate-node-ir
;;;; call (e.g. a cell dereference) instead of spilling to a local alloca.
;;;;
;;;; When arg-node is (~ c) where c is a cell, generate-node-ir returns:
;;;;   (values loaded-struct nil global-ptr)
;;;; The global-ptr is the addrspace(1) pointer into GPU memory.
;;;; The old code ignored it and spilled the loaded value to a local alloca,
;;;; causing the subsequent element store to write to local memory only.
;;;; The fix: if generate-node-ir returns a non-nil third value (the ptr),
;;;; use it directly as struct-ptr for the two-level GEP.
;;;; This ensures (set! (~ (values~ (~ c)) 2) 42) stores through the
;;;; global pointer and reaches GPU memory (fixes bug 029).
;;;; See: tests/spec/061-place-semantics/DESIGN.md
;;;; ============================================================



(defun %try-inline-struct-array-field-ptr
    (array-node builder module var-env di-builder di-scope location-map)
  "Bypass for array-returning struct field accessors (e.g. extents~, strides~).
   Resolves type aliases and canonical list types to mangled symbols so that
   scratch tensors (with def-type alias or with list type) get the same GEP
   treatment as named tensors.

   Returns a GEP pointer to the array field, or NIL if the pattern is not matched."
  (when (and (semantic-call-p array-node)
             (= (length (semantic-call-args array-node)) 1))
    (let* ((call-type (semantic-call-type array-node))
           (raw-type  (if (and (listp call-type)
                               (= (length call-type) 1)
                               (listp (first call-type)))
                          (first call-type)
                          call-type)))
      (when (%array-type-p (resolve-type-alias raw-type))
        (let* ((call-name    (semantic-call-name array-node))
               (name-str     (symbol-name call-name)))
          (when (and (> (length name-str) 1)
                     (char= (cl:char name-str (1- (length name-str))) #\~))
            (let* ((field-name-str  (subseq name-str 0 (1- (length name-str))))
                   (arg-node        (first (semantic-call-args array-node)))
                   (raw-type-sym    (semantic-node-type arg-node))
                   ;; NEW v2: resolve alias then expand storage handle spec,
                   ;; then mangle if it's a tensor/vector/matrix family.
                   (struct-type-sym
                    (let* (;; 1. Resolve type alias (e.g. SC-INT-MAT -> (matrix int ...))
                              (resolved-alias (resolve-type-alias raw-type-sym))
                              ;; 2. Expand storage handle (e.g. (matrix ...) -> (tensor ... 2 ...))
                              (expanded (if (consp resolved-alias)
                                            (expand-storage-handle-type-specifier resolved-alias)
                                            resolved-alias))
                              ;; 3. Check for tensor-family canonical head
                              (head (when (consp expanded) (first expanded))))
                      (if (and head
                               (symbolp head)
                               (member (symbol-name head)
                                          '("TENSOR" "VECTOR" "MATRIX") :test #'string-equal))
                          ;; Mangle to symbol (result interned in same pkg as head)
                          (mangle-template-struct-name head (rest expanded))
                          ;; Otherwise keep original (already-mangled symbol or non-tensor type)
                          raw-type-sym)))
                   (struct-def      (when (symbolp struct-type-sym)
                                      (lookup-struct-definition struct-type-sym))))
              (when struct-def
                (let ((physical-index (%lookup-field-physical-index struct-def field-name-str)))
                  (when physical-index
                    (log:info "028-fix v2: inlining struct accessor ~a (field '~a' idx=~a, resolved from ~a)"
                              call-name field-name-str physical-index raw-type-sym)
                    (let* ((struct-llvm-type (ensure-struct-llvm-type struct-type-sym))
                           (struct-ptr
                             (if (semantic-var-read-p arg-node)
                                 (let ((alloca (gethash (semantic-var-read-name arg-node) var-env)))
                                   (log:info "028-fix v2: using alloca for var ~a" (semantic-var-read-name arg-node))
                                   alloca)
                                 (multiple-value-bind (sv _loc global-ptr)
                                     (generate-node-ir arg-node builder module var-env
                                                       di-builder di-scope location-map)
                                   (declare (ignore _loc))
                                   (if (and global-ptr (not (cffi:null-pointer-p global-ptr)))
                                       (progn
                                         (log:info "029-fix v2: cell-of-struct accessor: using global ptr directly")
                                         global-ptr)
                                       (let ((spill (llvm-build-alloca builder struct-llvm-type "struct_spill")))
                                         (log:info "028-fix v2: spilling struct value to local alloca")
                                         (llvm-build-store builder sv spill)
                                         spill))))))
                      (cffi:with-foreign-object (gep-indices :pointer 2)
                        (setf (cffi:mem-aref gep-indices :pointer 0)
                              (llvm-const-int (llvm-int32-type) 0 nil))
                        (setf (cffi:mem-aref gep-indices :pointer 1)
                              (llvm-const-int (llvm-int32-type) physical-index nil))
                        (llvm-build-in-bounds-gep2
                         builder struct-llvm-type struct-ptr gep-indices 2 "arr_field_ptr")))))))))))))


(defun generate-llvm-ir (semantic-function module builder di-builder di-compile-unit location-map)
  "Top-level function to generate LLVM IR for a given semantic function.

   Endeavour 156: binds *mma-lowering* for the extent of this function's code generation, and
   resets *xe-native-operand-elem* so an operand kind recorded for one kernel cannot leak into the
   next."
  (log:warn "GENERATE-LLVM-IR: ~a Params: ~a Ret: ~a"
            (semantic-function-name semantic-function)
            (semantic-function-param-list semantic-function)
            (semantic-function-return-type semantic-function))
  (log:warn "BODY: ~a" (semantic-function-body semantic-function))
  (let ((*mma-lowering* (%kernel-mma-lowering semantic-function))
        (*xe-native-operand-elem* nil))
    (log:debug "generate-llvm-ir: ~a uses mma lowering ~a"
               (semantic-function-name semantic-function) *mma-lowering*)
    (multiple-value-bind (func di-subprogram)
        (generate-function-prototype semantic-function module di-builder di-compile-unit location-map)
      (when func
            (ensure-opencl-kernel-metadata func semantic-function module)
            (generate-function-body semantic-function func di-subprogram builder module di-builder location-map)))))

(defgeneric generate-node-ir (node builder module var-env di-builder di-scope location-map)
  (:documentation "Generates LLVM IR for a single semantic node."))

(defun %get-di-location (node module di-builder di-scope location-map)
  "Helper: Creates and returns a debug location if debug metadata is available."
  (when (and di-builder di-scope location-map)
    (let* ((loc (semantic-node-source-location node))
           (line (gethash loc location-map 0)))
      (llvm-di-builder-create-debug-location (llvm-get-module-context module)
                                             line 0 di-scope (cffi:null-pointer)))))


;; src/codegen.lisp
;;
;; BUG 033 -- the --debug memory fault.  NOT a DIBuilder null/garbage-argument bug, which
;; is what the entry had assumed for months; every one of those theories was tested and
;; cleared (a valid basic-type encoding, a minimal 1-element subroutine type, and the
;; size_t marshalling all still faulted, and the kernel's generate-debug-info in fact
;; RETURNS NORMALLY).
;;
;; LLVM's IRBuilder CONSTANT-FOLDS.  An arithmetic build call whose operands are both
;; compile-time constants does not produce an instruction at all -- it returns a Constant.
;; In 056/07 the `:c-t` struct fields make (* 2.0 3.0) fold to the Constant
;; `float 6.000000e+00`, and Crisp then handed THAT to LLVMInstructionSetDebugLoc, whose
;; implementation is an UNCHECKED unwrap<Instruction>(Inst)->setDebugLoc(...).  Undefined
;; behaviour; on Windows it dereferences a garbage vtable and dies at #x6.
;;
;; Measured, with LLVMIsAInstruction / LLVMIsAConstant at the attach site:
;;     [attach] node=SEMANTIC-MUL  INSTRUCTION?=NO  CONSTANT?=YES
;;              value = float 6.000000e+00        <-- the fold
;;     [attach] node=SEMANTIC-CALL INSTRUCTION?=yes ... %call_tmp = call float @x__point(...)
;; Skipping the attach for the non-instruction let the same compile run to completion
;; through llvm-di-builder-finalize.
;;
;; This is why only SOME specs fault: it is not "build-heap dependent" as recorded, it is
;; deterministic and keyed on whether a spec contains FOLDABLE CONSTANT ARITHMETIC.  It is
;; also why the family of symptoms looked unrelated -- the 138 make-view / ring-get faults
;; fold constant offsets the same way, and CI's "garbage-typed ret" is the same UB landing
;; differently on another platform.
;;
;; The DILocation is still CREATED and returned, so callers that thread it (they bind it as
;; DI-LOCATION and pass it on) are unaffected; only the attach is skipped.  A folded
;; constant has no instruction to carry a location, so there is nothing to lose.
(defun %attach-debug-loc (inst node module di-builder di-scope location-map)
  "Helper: Creates and attaches a debug location to the instruction if metadata is available.

   BUG 033: LLVMInstructionSetDebugLoc is an unchecked unwrap<Instruction>, so INST is
   verified with LLVMIsAInstruction first.  IRBuilder constant-folds, so a build call over
   compile-time-constant operands yields a Constant, not an Instruction, and attaching to
   it is undefined behaviour (a hard memory fault on Windows under --debug).  The
   DILocation is still created and returned either way."
  (let ((di-loc (%get-di-location node module di-builder di-scope location-map)))
    (when (and di-loc
               inst
               (not (cffi:null-pointer-p inst))
               (not (cffi:null-pointer-p
                     (crisp.llvm-bindings::llvm-is-a-instruction inst))))
      (llvm-instruction-set-debug-loc inst di-loc))
    di-loc))

(defun generate-expression-ir (builder module var-env di-builder di-scope location-map node)
  "Recursively generates IR for a single expression node."
  (generate-node-ir node builder module var-env di-builder di-scope location-map))

(defmethod generate-node-ir ((node semantic-return) builder module var-env di-builder di-scope location-map)
  "Generates IR for an implicit return. The value is just the value of the inner node."
  (generate-node-ir (semantic-return-value-node node) builder module var-env di-builder di-scope location-map))

(defmethod generate-node-ir ((node semantic-explicit-return) builder module var-env di-builder di-scope location-map)
  "Generates IR for an explicit (return ...) form."
  (let* ((return-types (semantic-explicit-return-type node))
         (value-nodes (semantic-explicit-return-value-nodes node)))
    (cond
     ;; Single return value, just generate the value.
     ((and return-types (= (length return-types) 1) (not (null (first return-types))))
       (generate-node-ir (first value-nodes) builder module var-env di-builder di-scope location-map))
     ;; Multiple return values, build a struct.
     ((> (length return-types) 1)
       (log:debug "MVR Codegen: Building struct for types: ~s" return-types)
       (let* ((struct-type (get-llvm-return-type module return-types))
              ;; Start with an undefined struct value. We will build it up.
              (agg-val (llvm-get-undef struct-type)))
         (log:debug "MVR Codegen: Struct type: ~s, initial undef value: ~s" struct-type agg-val)

         ;; Iteratively insert each value into the aggregate.
         ;; Each `insertvalue` returns a *new* aggregate value.
         (loop for i from 0
               for val-node in value-nodes
               do (multiple-value-bind (val-ir val-loc)
                      (generate-node-ir val-node builder module var-env di-builder di-scope location-map)
                    (declare (ignore val-loc))
                    (log:debug "MVR Codegen: Inserting value ~s into index ~a of aggregate ~s" val-ir i agg-val)
                    (setf agg-val (llvm-build-insert-value builder agg-val val-ir i (format nil "mvr_val_~a" i)))))
         (values agg-val nil)))
     ;; No return values (void return)
     (t (values nil nil)))))

(defun resolve-keyword-constant (kw)
  "Resolves a keyword to its integer value by searching all registered enumerations."
  (if (integerp kw) kw
      (progn
       (maphash (lambda (name enum-def)
                  (declare (ignore name))
                  (let ((memb (assoc kw (crisp.compiler::enumeration-def-members enum-def))))
                    (when memb (return-from resolve-keyword-constant (cdr memb)))))
                *crisp-enums*)
       ;; Fallback: Hash the keyword for generic usage (e.g. &key tags)
       (ldb (byte 32 0) (sxhash kw)))))

;; -- literal value --

(defun %generate-keyword-literal-ir (value)
  "Helper: Generates IR for keyword/symbol/quote literals."
  (let ((ival (resolve-keyword-constant value)))
    (llvm-const-int (llvm-int32-type) ival nil)))

(defun %generate-cell-literal-ir (builder module var-env type-spec value)
  "Helper: Generates IR for cell literals (scratch cells)."
  (declare (ignore value))
  ;; Need to find the implicit argument corresponding to this cell literal.
  ;; We rely on the unique-name generated in Pass 1 (which used a deterministic counter).
  ;; So long as we traverse in the exact same order (which we do), we can reconstruct the ID.
  (let* ((base-type (first type-spec))
         (context crisp.compiler::*compiler-context*) ;; Access global context for function name
         (binding-name (or (crisp.compiler::compiler-context-current-binding-name context) '__storage))
         (fn-name (and context (crisp.compiler::compiler-context-current-compiling-function context))) ;; Use compiling-function, not scanning
         (counter (incf crisp.compiler::*scratch-cell-counter*))
         ;; Reconstruct the Unique Name
         (unique-name-str (format nil "~a_FROM_~a_~d" binding-name fn-name counter))
         (unique-name (intern unique-name-str (symbol-package binding-name)))

         ;; Lookup directly in environment (injected by internal-compile-function)
         (storage-alloca (gethash unique-name var-env)))

    (log:info "Pass 2: make-scratch-cell ~a -> looking for implicit: ~a (Found? ~a)" binding-name unique-name (not (null storage-alloca)))

    (unless storage-alloca
      (error "Missing implicit argument ~a for make-scratch-cell. Environment keys: ~s"
        unique-name (alexandria:hash-table-keys var-env)))

    (let* ((as (if (consp type-spec) (nth 2 type-spec) :global))
           ;; Use the specific storage type (templated logic)
           (storage-spec `(storage ,as))
           (storage-type (crisp-type-to-llvm-type storage-spec module))
           ;; Bitcast the alloca (which is a cell*) to a storage* to load the first member
           (storage-ptr-type (llvm-pointer-type storage-type 0))
           (casted-ptr (llvm-build-bit-cast builder storage-alloca storage-ptr-type "cast_sc_storage"))
           (storage-val (llvm-build-load2 builder storage-type casted-ptr "storage_val"))
           (mangled-name (mangle-template-struct-name base-type (rest type-spec)))
           (cell-struct-type (ensure-struct-llvm-type mangled-name))
           (cell-undef (llvm-get-undef cell-struct-type))
           (cell-0 (llvm-build-insert-value builder cell-undef storage-val 0 "parent"))
           (cell-1 (llvm-build-insert-value builder cell-0
                                            (llvm-const-int (llvm-int64-type) 0 nil)
                                            1 "offset"))
           (cell-handle (llvm-build-alloca builder cell-struct-type "cell_lit_handle")))
      (llvm-build-store builder cell-1 cell-handle)
      ;; RETURN THE VALUE (cell-1), NOT THE POINTER (cell-handle).
      ;; The alloca above is still useful if this literal is being bound to a variable 
      ;; (the caller's let-binding logic might expect an alloca to be available in var-env, 
      ;; but generate-expression-ir returns the VALUE). 
      ;; Wait, let-binding logic uses the returned value to store into ITS own alloca. 
      ;; So returning the value is correct.
      cell-1)))

(defun %generate-enum-literal-ir (builder value llvm-type)
  "Helper: Generates IR for enum literals."
  (let* ((val (resolve-keyword-constant value))
         (target-type (or llvm-type (llvm-int32-type)))
         (val-i64 (llvm-const-int (llvm-int64-type) (ldb (byte 64 0) val) nil)))
    (llvm-build-trunc builder val-i64 target-type "enum_trunc")))

(defun %generate-scalar-literal-ir (builder value llvm-type crisp-type)
  "Helper: Generates IR for scalar (int/float) literals."
  (cond
   ;; Integer types
   ((member (crisp-type-category crisp-type) '(:signed-int :unsigned-int))
     (if (zerop value)
         (llvm-const-null llvm-type)
         (let ((val-i64 (llvm-const-int (llvm-int64-type) (ldb (byte 64 0) value) nil)))
           (if (= (crisp-type-size crisp-type) 64)
               val-i64
               (llvm-build-trunc builder val-i64 llvm-type "int_trunc")))))

   ;; Float types
   ((eq (crisp-type-category crisp-type) :float)
     (progn
       ;; 176: an INFINITE float constant under :fast precision is undefined (LLVM's ninf) -- warn rather
       ;; than refuse, because precision can be forced from the command line.  Checked HERE, at codegen,
       ;; because a (with-precision (fast) ...) region scopes *math-precision* over codegen only.
       (when (and (floatp value) (sb-ext:float-infinity-p value) (eq *math-precision* :fast))
         (log:warn "176: infinite float constant under :fast precision")
         (format *error-output* "WARNING: (type-infinity ...) yields an infinity under :fast precision, where the compiler may assume no value is infinite -- the result is undefined.  Use (type-max T) / (type-min T), or an :ieee region.~%"))
       (llvm-const-real llvm-type (coerce value 'double-float))))

   ;; Void
   ((eq (crisp-type-category crisp-type) :void)
     nil)

   (t
     (error "Codegen for literal of unknown type category: ~a" (crisp-type-name crisp-type)))))



(defun %generate-tensor-scratch-literal-ir (builder module var-env type-spec value)
  "Generates IR for a scratch tensor/vector/matrix literal.

   Unlike scratch cells, scratch tensors use Option B (full SROA): the host
   passes every field of the tensor record individually (ptr, bytesize, each
   offset, stride, extent, and length).  The SROA/reconstruction machinery
   in internal-compile-function therefore delivers a fully-assembled tensor
   record value into var-env under the unique implicit-arg name.

   All we need to do here is:
     1. Reconstruct the deterministic unique name (same counter + ordering as Pass 1).
     2. Look up the tensor alloca in var-env.
     3. Load and return the tensor value."
  (declare (ignore module value))
  (let* ((context *compiler-context*)
         (binding-name (or (compiler-context-current-binding-name context) '__storage))
         (fn-name (and context (compiler-context-current-compiling-function context)))
         (counter (incf *scratch-cell-counter*))
         (unique-name-str (format nil "~a_FROM_~a_~d" binding-name fn-name counter))
         (unique-name (intern unique-name-str (symbol-package binding-name)))
         (tensor-alloca (gethash unique-name var-env)))

    (log:info "Pass 2: scratch tensor ~a -> implicit: ~a (found? ~a)"
              binding-name unique-name (not (null tensor-alloca)))

    (unless tensor-alloca
      (error "Missing implicit argument ~a for ~a. var-env keys: ~s"
             unique-name type-spec (alexandria:hash-table-keys var-env)))

    ;; The alloca holds the fully-assembled tensor record (all fields provided
    ;; by the host via SROA expansion).  Load and return the value.
    (let* ((mangled-name (mangle-template-struct-name (first type-spec) (rest type-spec)))
           (tensor-struct-type (ensure-struct-llvm-type mangled-name))
           (tensor-val (llvm-build-load2 builder tensor-struct-type tensor-alloca "scratch_tensor_val")))
      tensor-val)))




(defmethod generate-node-ir ((node semantic-literal) builder module var-env
                             di-builder di-scope location-map)
  "Generates IR for a literal value.
   Extended to handle scratch tensor/vector/matrix literals."
  (let* ((type-spec (semantic-literal-value-type node))
         (value (semantic-literal-value node))
         (llvm-type (unless (member type-spec '(keyword symbol quote))
                      (crisp-type-to-llvm-type type-spec module)))
         (result
          (cond
           ;; Keywords/symbols/quotes (simple case)
           ((or (eq type-spec 'keyword) (eq type-spec 'symbol) (eq type-spec 'quote))
             (%generate-keyword-literal-ir value))

           ;; Parameterized types (lists)
           ((listp type-spec)
             (let ((base-type (first type-spec)))
               (cond
                ;; Function literals
                ((or (eq base-type :function-literal) (eq base-type :function-type))
                  (llvm-get-undef llvm-type))

                ;; Keywords/symbols in list form
                ((or (eq base-type 'keyword) (eq base-type 'symbol))
                  (%generate-keyword-literal-ir value))

                ;; Cell literals (scratch cell)
                ((eq base-type 'cell)
                  (%generate-cell-literal-ir builder module var-env type-spec value))

                ;; Tensor/vector/matrix scratch literals
                ((string-equal (symbol-name base-type) "TENSOR")
                  (%generate-tensor-scratch-literal-ir builder module var-env type-spec value))

                (t
                  (error "Codegen not implemented for literal of type ~a" type-spec)))))

           ;; Simple or singleton types
           ((or (symbolp type-spec)
                (and (consp type-spec) (member (first type-spec) '(keyword symbol quote))))
             (let ((type-sym (if (consp type-spec) (first type-spec) type-spec)))
               (cond
                ;; Enums
                ((or (gethash type-spec *crisp-enums*)
                     (member type-sym '(keyword symbol quote)))
                  (%generate-enum-literal-ir builder value llvm-type))
                ;; Scalars (int/float/etc.)
                (t
                  (let ((crisp-type (gethash type-sym *crisp-types*)))
                    (unless crisp-type
                      (error "Codegen: Literal type ~a not found in *crisp-types* or *crisp-enums*"
                             type-spec))
                    (%generate-scalar-literal-ir builder value llvm-type crisp-type))))))

           (t
             (error "Codegen not implemented for literal of type ~a" type-spec))))

         (di-location (%get-di-location node module di-builder di-scope location-map)))
    (values result di-location)))


;; -- reading a variable --

(defmethod generate-node-ir ((node semantic-var-read) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for reading a variable.
   IGC workaround: emits a volatile load when NODE is tagged in
   *volatile-var-reads*."
  (declare (ignore di-builder di-scope location-map))
  (log:debug "Generating IR for var-read: ~s" (semantic-var-read-name node))
  (let* ((var-name (semantic-var-read-name node))
         (alloca (gethash var-name var-env)))
    (when (null alloca)
      (log:error "CRITICAL: Var ~a not found in var-env!" var-name)
      (log:error "Var-env keys: ~a" (alexandria:hash-table-keys var-env)))
    (let* ((type (crisp-type-to-llvm-type (semantic-var-read-type node) module))
           (loaded-name (string-downcase (format nil "~a" var-name)))
           (load-inst (llvm-build-load2 builder type alloca loaded-name)))
      (log:info "Var-read: ~a. Alloca: ~a. Type: ~a" var-name alloca type)
      (when (gethash node *volatile-var-reads*)
        (log:debug "Var-read ~a marked volatile (IGC workaround)" var-name)
        (crisp.llvm-bindings::llvm-set-volatile load-inst 1))
      (values load-inst nil))))

;; -- addition --
(defun get-type-cat-safe (type-name type-obj)
  (cond
   (type-obj (crisp-type-category type-obj))
   ((and (symbolp type-name) (gethash type-name *crisp-enums*)) :signed-int)
   ((and (consp type-name) (eq (first type-name) 'c-pointer)) :pointer)
   (t nil)))




;; src/codegen.lisp  (REPLACES build-cast-if-needed -- 156: FROM-TYPE is a struct; the
;; symbol to test is the FROM-TYPE-NAME parameter)
(defun build-cast-if-needed (builder module from-val from-type-name to-type-name)
  "Builds LLVM cast instruction if types differ, with alias resolution.
   MODULE is required to resolve types correctly.
   Cross-package same-name fix: USHORT2 may be in :crisp-language or :crisp.compiler;
   treat same symbol-name as no-op cast."
  ;; Resolve aliases first
  (let ((from-type-name (resolve-type-alias from-type-name))
           (to-type-name (resolve-type-alias to-type-name)))
    ;; Fast path: identical (eq)
    (if (equal from-type-name to-type-name)
        (progn
         (log:debug "build-cast-if-needed: No cast needed for ~s" from-type-name)
         from-val)
        ;; Cross-package same-name: CRISP.COMPILER::USHORT2 == CRISP-LANGUAGE::USHORT2
        (if (and (symbolp from-type-name) (symbolp to-type-name)
                 (string= (symbol-name from-type-name) (symbol-name to-type-name)))
            (progn
             (log:debug "build-cast-if-needed: cross-package same-name, no cast needed for ~s" from-type-name)
             from-val)
            (let* ((from-type (if (symbolp from-type-name) (gethash from-type-name *crisp-types*) nil))
                   (to-type (if (symbolp to-type-name) (gethash to-type-name *crisp-types*) nil))
                   (to-llvm-type (crisp-type-to-llvm-type to-type-name module))
                   (from-cat (get-type-cat-safe from-type-name from-type))
                   (to-cat (get-type-cat-safe to-type-name to-type)))
              (log:debug "build-cast-if-needed: Casting from ~s to ~s" from-type-name to-type-name)
              (cond
               ;; Keywords and symbols cast to int
               ((and (or (member from-type-name '(keyword symbol quote))
                         (and (listp from-type-name) (member (first from-type-name) '(keyword symbol quote))))
                     (member to-cat '(:signed-int :unsigned-int)))
                 (let ((to-size (if to-type (crisp-type-size to-type) 32)))
                   (cond
                    ((< to-size 32)
                      (llvm-build-trunc builder from-val to-llvm-type "trunc_kw_cast"))
                    ((> to-size 32)
                      (llvm-build-sext builder from-val to-llvm-type "sext_kw_cast"))
                    (t from-val))))
               ((and (member from-cat '(:signed-int :unsigned-int))
                     (eq to-cat :float))
                 (if (eq from-cat :signed-int)
                     (llvm-build-si-to-fp builder from-val to-llvm-type "si2fp_cast")
                     (llvm-build-ui-to-fp builder from-val to-llvm-type "ui2fp_cast")))
               ((and (member from-cat '(:signed-int :unsigned-int))
                     (member to-cat '(:signed-int :unsigned-int)))
                 (let ((from-size (crisp-type-size from-type))
                       (to-size (crisp-type-size to-type)))
                   (cond
                    ((< to-size from-size)
                      (llvm-build-trunc builder from-val to-llvm-type "trunc_cast"))
                    ((> to-size from-size)
                      (if (eq from-cat :signed-int)
                          (llvm-build-sext builder from-val to-llvm-type "sext_cast")
                          (llvm-build-zext builder from-val to-llvm-type "zext_cast")))
                    (t from-val))))
               ((and (eq from-cat :float) (eq to-cat :float))
                 (let ((from-size (crisp-type-size from-type))
                       (to-size (crisp-type-size to-type)))
                   (cond
                    ((< to-size from-size)
                      ;; Endeavour 186: on SPIR-V a bfloat16 is carried as i16 (endeavour 155), and
                      ;; `fptrunc float ... to i16` is not a legal cast -- encode the bits instead,
                      ;; rounding to nearest-even exactly as fptrunc does on a native-bfloat backend.
                      (if (%bf16-dest-as-i16-p to-type-name to-llvm-type)
                          (%f32-to-bf16-bits-rne
                           builder
                           (if (cffi:pointer-eq (llvm-type-of from-val) (llvm-float-type))
                               from-val
                               (llvm-build-fp-trunc builder from-val (llvm-float-type) "bf16_via_f32")))
                          (llvm-build-fp-trunc builder from-val to-llvm-type "fptrunc_cast")))
                    ((> to-size from-size)
                      ;; Endeavour 156: a bfloat16 reaches codegen as i16 on the SPIR-V backend
                      ;; (endeavour 155 rewrote the type so Intel sees raw 16-bit integers), so
                      ;; `fpext i16 ... to float` is emitted for (to-float <bfloat16>) and is not a
                      ;; legal cast -- llvm-as rejects it.  A bf16 IS an f32 with the low 16
                      ;; mantissa bits dropped, so widening is a SHIFT: zext to i32, shl 16,
                      ;; bitcast to float.  Exactly the inverse of %coop-coerce-scalar's
                      ;; f32 -> bf16 (bitcast -> lshr 16 -> trunc).
                      (if (%bf16-as-i16-p from-val from-type-name)
                          (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
                                 (wide (llvm-build-zext builder from-val i32 "bf16_zext"))
                                 (up   (crisp.llvm-bindings::llvm-build-shl
                                        builder wide (llvm-const-int i32 16 nil) "bf16_shl")))
                            (crisp.llvm-bindings::llvm-build-bit-cast
                             builder up (llvm-float-type) "bf16_to_f32"))
                          (llvm-build-fp-ext builder from-val to-llvm-type "fpext_cast")))
                    (t from-val))))
               ((and (eq from-cat :float) (member to-cat '(:signed-int :unsigned-int)))
                 (if (eq to-cat :signed-int)
                     (llvm-build-fp-to-si builder from-val to-llvm-type "fp2si_cast")
                     (llvm-build-fp-to-ui builder from-val to-llvm-type "fp2ui_cast")))
               ((and (member from-cat '(:signed-int :unsigned-int))
                     (eq to-cat :pointer))
                 (let ((as (llvm-get-pointer-address-space to-llvm-type)))
                   (if (= as 0)
                       (llvm-build-int-to-ptr builder from-val to-llvm-type "int2ptr_cast")
                       (let* ((generic-ptr-type (crisp-type-to-llvm-type '(c-pointer) module))
                              (tmp-ptr (llvm-build-int-to-ptr builder from-val generic-ptr-type "int2generic")))
                         (llvm-build-addrspace-cast builder tmp-ptr to-llvm-type "generic2as_cast")))))
               ((and (eq from-cat :pointer) (member to-cat '(:signed-int :unsigned-int)))
                 (llvm-build-ptr-to-int builder from-val to-llvm-type "ptr2int_cast"))
               ((and (eq from-cat :pointer) (eq to-cat :pointer))
                 (let ((from-as (llvm-get-pointer-address-space (llvm-type-of from-val)))
                       (to-as (llvm-get-pointer-address-space to-llvm-type)))
                   (if (= from-as to-as)
                       (llvm-build-bit-cast builder from-val to-llvm-type "ptr2ptr_cast")
                       (llvm-build-addrspace-cast builder from-val to-llvm-type "ptr2ptr_ascast"))))
               ;; Handle casts between derived types with same base type (same memory layout)
               ((and (symbolp from-type-name) (symbolp to-type-name))
                 (let ((from-base (get-type-base from-type-name))
                          (to-base (get-type-base to-type-name)))
                   (if (eq from-base to-base)
                       (progn
                        (log:debug "Derived type cast: ~a -> ~a (same base ~a, no-op)"
                                   from-type-name to-type-name from-base)
                        from-val)
                       (progn
                        (log:error "CODEGEN CAST ERROR: ~a -> ~a" from-type-name to-type-name)
                        (log:error "  From Type: ~a (cat: ~a, base: ~a)" from-type from-cat from-base)
                        (log:error "  To Type:   ~a (cat: ~a, base: ~a)" to-type to-cat to-base)
                        (log:error "  Value dump: ~a" (llvm-print-value-to-string from-val))
                        (error "Unsupported value cast from ~a to ~a" from-type-name to-type-name)))))
               (t
                (log:error "CODEGEN CAST ERROR: ~a -> ~a" from-type-name to-type-name)
                (log:error "  From Type: ~a (cat: ~a)" from-type from-cat)
                (log:error "  To Type:   ~a (cat: ~a)" to-type to-cat)
                (log:error "  Value dump: ~a" (llvm-print-value-to-string from-val))
                (error "Unsupported value cast from ~a to ~a" from-type-name to-type-name))))))))

(defun %apply-precision-fmf (inst)
  "Endeavor 126: when *math-precision* is :fast, stamp all fast-math flags on the
   FP-math instruction INST (guarded by llvm-can-value-use-fast-math-flags). Returns
   INST so it can wrap a build call inline. No-op under :ieee (plain FP left as-is).
   Per-instruction FMF is the only path the LLVM->SPIR-V translator honours."
  (when (and (eq *math-precision* :fast)
             inst (not (cffi:null-pointer-p inst))
             (/= 0 (llvm-can-value-use-fast-math-flags inst)))
    (llvm-set-fast-math-flags inst +llvm-fast-math-all+))
  inst)

;;; ---------------------------------------------------------------------------
;;; Endeavor 128 (Phase 2): fast-precision transcendentals on SPV -> OpenCL
;;; native_* builtins.
;;;
;;; Under `fast`, a transcendental with a native variant (sin/cos/tan/exp/log/
;;; log2/powr) is emitted as a call to the Itanium-mangled OpenCL builtin
;;; (e.g. _Z10native_sinf) instead of the precise `llvm.*` intrinsic. The
;;; LLVM->SPIR-V translator maps such calls to the native_* OpenCL.std ExtInst,
;;; BUT ONLY when the module carries !opencl.ocl.version metadata (otherwise the
;;; call stays an imported OpFunctionCall -> unresolved on L0). native_ builtins
;;; are f32-only and SPV-only; f64 / non-SPV / no-native-variant fall back to the
;;; precise intrinsic (still FMF-stamped under fast).
;;; ---------------------------------------------------------------------------

(defun %native-builtin-mangled-name (base-name arity)
  "Itanium-mangled name of an OpenCL native builtin taking ARITY float args.
   native_sin/1 -> _Z10native_sinf ; native_powr/2 -> _Z11native_powrff."
  (format nil "_Z~d~a~a" (length base-name) base-name
          (make-string arity :initial-element #\f)))

(defparameter *native-builtin-mangled-names*
  '("_Z10native_sinf" "_Z10native_cosf" "_Z10native_tanf"
    "_Z10native_expf" "_Z10native_logf" "_Z11native_log2f"
    "_Z11native_powrff")
  "The mangled OpenCL native builtins Crisp may emit under fast precision on SPV.")

(defun %module-uses-native-builtin-p (module)
  "T if MODULE declares any OpenCL native_* builtin. Used to decide whether to
   inject !opencl.ocl.version so the translator recognises the mangled calls.
   (NB: `return` is shadowed to Crisp's RETURN in :crisp.compiler, so use `some`.)"
  (some (lambda (n)
          (not (cffi:null-pointer-p (llvm-get-named-function module n))))
        *native-builtin-mangled-names*))

(defun %module-uses-async-copy-builtin-p (module)
  "Endeavor 136 (SPV): T if MODULE declares the OpenCL async-copy/wait builtins
   (OpGroupAsyncCopy / OpGroupWaitEvents lowering).  The wait builtin has a single
   element-type-independent mangled name and every async load-tile is paired with an
   await, so it is a reliable, cheap indicator.  Like native_*, these are only lowered
   to opcodes when !opencl.ocl.version metadata is present."
  (not (cffi:null-pointer-p
        (llvm-get-named-function module "_Z17wait_group_eventsiPU3AS49ocl_event"))))

(defun %emit-opencl-version-metadata (module)
  "Endeavor 128: add !opencl.ocl.version / !opencl.spir.version = {2,0} so the
   LLVM->SPIR-V translator runs OpenCL-builtin recognition and maps native_*
   mangled calls to native_* OpenCL.std ExtInst. Without this metadata the calls
   translate to imported OpFunctionCall (unresolved at zeKernelCreate on L0).
   Endeavor 136 reuses this for the async_work_group_copy / wait_group_events builtins."
  (let* ((ctx (llvm-get-module-context module))
         (i32 (llvm-int32-type))
         (major-md (llvm-value-as-metadata (llvm-const-int i32 2 0)))
         (minor-md (llvm-value-as-metadata (llvm-const-int i32 0 0))))
    (cffi:with-foreign-object (arr :pointer 2)
      (setf (cffi:mem-aref arr :pointer 0) major-md
            (cffi:mem-aref arr :pointer 1) minor-md)
      (let* ((node (llvm-md-node-in-context2 ctx arr 2))
             (node-val (crisp.llvm-bindings::llvm-metadata-as-value ctx node)))
        (llvm-add-named-metadata-operand module "opencl.ocl.version" node-val)
        (llvm-add-named-metadata-operand module "opencl.spir.version" node-val)))))

;;; ---------------------------------------------------------------------------
;;; Endeavor 128 (Phase 4): transcendentals on PTX -> NVIDIA libdevice.
;;;
;;; NVPTX has no IEEE-precise native instruction for the transcendentals, and a
;;; bare `llvm.sin.f32` CRASHES llc. So on the PTX target a transcendental is
;;; emitted as a call to the libdevice symbol (__nv_sinf / __nv_sin, …); the user
;;; links libdevice.10.bc (reusing the FFI .bc plumbing), llc's NVPTX backend runs
;;; NVVMReflect from the nvvm-reflect-ftz module flag (driven by *denormal-handling*)
;;; and lowers the specialised body to native PTX. If libdevice is not linked the
;;; __nv_* symbol stays an undefined declaration -> we raise a clear compile error.
;;; ---------------------------------------------------------------------------

(defun %libdevice-fn-name (base f32-p)
  "libdevice symbol for BASE at the given width: __nv_sin -> __nv_sinf (f32) / __nv_sin (f64)."
  (format nil "~a~a" base (if f32-p "f" "")))

(defun %math-call-name (intrinsic-name native-name libdevice-base libdevice-fast-base arity size)
  "Select the concrete callee for a math intrinsic given target + precision:
   - PTX + fast + f32 with a fast libdevice variant -> __nv_fast_*f (Phase 3; the
     .approx hardware path, ftz driven by the nvvm-reflect-ftz flag);
   - PTX (ieee / f64 / no fast variant) -> precise libdevice __nv_*f / __nv_* (Phase 4);
   - SPV + fast + f32 with a native variant -> OpenCL native_* ExtInst (Phase 2);
   - everything else (SPV ieee, f64, generic) -> the precise llvm.* intrinsic."
  (cond
   ((and (eq *target-backend* :ptx) libdevice-fast-base
         (eq *math-precision* :fast) (= size 32))
     (%libdevice-fn-name libdevice-fast-base t))
   ((and (eq *target-backend* :ptx) libdevice-base)
     (%libdevice-fn-name libdevice-base (= size 32)))
   ((and native-name (eq *math-precision* :fast) (eq *target-backend* :spirv) (= size 32))
     (%native-builtin-mangled-name native-name arity))
   (t (format nil "~a.~a" intrinsic-name (if (= size 64) "f64" "f32")))))

(defun %set-nvvm-reflect-ftz (module ftz-p)
  "Set the nvvm-reflect-ftz module flag (Override behavior): 1 = flush-to-zero,
   0 = preserve. llc's NVPTX NVVMReflect pass reads it to resolve libdevice's
   __nvvm_reflect(\"__CUDA_FTZ\") calls at codegen time."
  (let* ((i32 (llvm-int32-type))
         (val-md (llvm-value-as-metadata (llvm-const-int i32 (if ftz-p 1 0) 0)))
         (key "nvvm-reflect-ftz"))
    ;; behavior 3 = LLVMModuleFlagBehaviorOverride (the C enum is 0-based: Error=0,
    ;; Warning=1, Require=2, Override=3 — this maps to IR-encoding 4). The binding's
    ;; comment lists the IR encoding; LLVMAddModuleFlag wants the C enum.
    (crisp.llvm-bindings::llvm-add-module-flag module 3 key (length key) val-md)))

(defun %ptx-finalize-libdevice (module)
  "PTX finalization for libdevice transcendentals. If the module calls any __nv_*
   (a transcendental lowered to a libdevice symbol): (1) error if it is still an
   undefined declaration -- libdevice.10.bc was not linked -- and (2) set the
   nvvm-reflect-ftz module flag from *denormal-handling*."
  (let ((uses-libdevice nil)
        (fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (uiop:string-prefix-p "__nv_" name))
          (setf uses-libdevice t)
          (when (zerop (crisp.llvm-bindings::llvm-count-basic-blocks fn))
            (error "Transcendental on the PTX target requires libdevice: '~a' is unresolved. Pass libdevice.10.bc (e.g. $CUDA_HOME/nvvm/libdevice/libdevice.10.bc) to the compiler." name))))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    (when uses-libdevice
      (%set-nvvm-reflect-ftz module (eq *denormal-handling* :ftz)))))

(defun %arith-category (type-name)
  "Category that decides which ARITHMETIC instruction family applies to TYPE-NAME.
   Scalars: their own crisp-type-category. Device vectors (float4, ushort2, half3 ...): the
   category of their ELEMENT type, found by stripping the trailing lane count from the name --
   the registry names every device vector <element><width> and does not record the element
   category itself (BUG 060). Returns NIL when TYPE-NAME is unknown."
  (let ((ct (and type-name (gethash type-name *crisp-types*))))
    (cond
      ((null ct) nil)
      ((not (eq (crisp-type-category ct) :device-vector))
       (crisp-type-category ct))
      (t
       (let* ((name (symbol-name type-name))
              (end (or (position-if-not #'digit-char-p name :from-end t) -1))
              (base-name (subseq name 0 (1+ end)))
              (base-ct (or (let ((s (find-symbol base-name :crisp-language)))
                             (and s (gethash s *crisp-types*)))
                           (let ((s (find-symbol base-name :crisp.compiler)))
                             (and s (gethash s *crisp-types*))))))
         (log:debug "%arith-category: device vector ~a -> element ~a -> ~a"
                    type-name base-name (and base-ct (crisp-type-category base-ct)))
         (and base-ct (crisp-type-category base-ct)))))))

(defmacro def-binary-op-codegen (node-type int-inst float-inst accessor-prefix)
  (let ((left-accessor (intern (format nil "~a-LEFT-ARG" accessor-prefix)))
        (right-accessor (intern (format nil "~a-RIGHT-ARG" accessor-prefix)))
        (type-accessor (intern (format nil "~a-TYPE" accessor-prefix))))
    `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
       ,(format nil "Generates IR for ~a." node-type)
       (multiple-value-bind (lhs lhs-loc) (generate-node-ir (,left-accessor node) builder module var-env di-builder di-scope location-map)
         (declare (ignore lhs-loc))
         (multiple-value-bind (rhs rhs-loc) (generate-node-ir (,right-accessor node) builder module var-env di-builder di-scope location-map)
           (declare (ignore rhs-loc))
           (let* ((result-type-name (,type-accessor node))
                  (lhs-type-name (get-single-value-type (,left-accessor node)))
                  (rhs-type-name (get-single-value-type (,right-accessor node)))
                  ;; Ensure MVR structs are unpacked
                  (lhs-raw (extract-primary-value builder lhs (semantic-node-type (,left-accessor node))))
                  (rhs-raw (extract-primary-value builder rhs (semantic-node-type (,right-accessor node))))
                  (casted-lhs (build-cast-if-needed builder module lhs-raw lhs-type-name result-type-name))
                  (casted-rhs (build-cast-if-needed builder module rhs-raw rhs-type-name result-type-name))
                  ;; BUG 060: dispatch on the ARITHMETIC category, which for a device vector is its
                  ;; ELEMENT's category.  crisp-type-category alone says :device-vector for float4,
                  ;; so every float-vector op used to take the integer instruction -- invalid IR.
                  (crisp-type (%arith-category result-type-name))
                  (inst (if (eq crisp-type :float)
                            (%apply-precision-fmf (,float-inst builder casted-lhs casted-rhs "fop_tmp"))
                            (,int-inst builder casted-lhs casted-rhs "iop_tmp")))
                  (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
             (values inst di-location)))))))

(def-binary-op-codegen semantic-add llvm-build-add llvm-build-fadd "SEMANTIC-ADD")
(def-binary-op-codegen semantic-sub llvm-build-sub llvm-build-fsub "SEMANTIC-SUB")
(def-binary-op-codegen semantic-mul llvm-build-mul llvm-build-fmul "SEMANTIC-MUL")
;; Endeavour 185 / BUG 062: semantic-div is written out (not def-binary-op-codegen) so the
;; integer instruction follows signedness -- udiv for unsigned.
(defmethod generate-node-ir ((node semantic-div) builder module var-env di-builder di-scope location-map)
  "Generates IR for SEMANTIC-DIV.  Endeavour 185 / BUG 062: udiv for unsigned integer types."
  (multiple-value-bind (lhs lhs-loc) (generate-node-ir (semantic-div-left-arg node) builder module var-env di-builder di-scope location-map)
    (declare (ignore lhs-loc))
    (multiple-value-bind (rhs rhs-loc) (generate-node-ir (semantic-div-right-arg node) builder module var-env di-builder di-scope location-map)
      (declare (ignore rhs-loc))
      (let* ((result-type-name (semantic-div-type node))
             (lhs-type-name (get-single-value-type (semantic-div-left-arg node)))
             (rhs-type-name (get-single-value-type (semantic-div-right-arg node)))
             (lhs-raw (extract-primary-value builder lhs (semantic-node-type (semantic-div-left-arg node))))
             (rhs-raw (extract-primary-value builder rhs (semantic-node-type (semantic-div-right-arg node))))
             (casted-lhs (build-cast-if-needed builder module lhs-raw lhs-type-name result-type-name))
             (casted-rhs (build-cast-if-needed builder module rhs-raw rhs-type-name result-type-name))
             (category (%arith-category result-type-name))
             (inst (case category
                     (:float (%apply-precision-fmf (llvm-build-fdiv builder casted-lhs casted-rhs "fop_tmp")))
                     (:unsigned-int (llvm-build-udiv builder casted-lhs casted-rhs "iop_tmp"))
                     (t (llvm-build-sdiv builder casted-lhs casted-rhs "iop_tmp"))))
             (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
        (values inst di-location)))))

(defmacro def-unary-math-codegen (node-type intrinsic-name &optional native-name libdevice-base libdevice-fast-base)
  "Codegen for a unary FP math intrinsic. INTRINSIC-NAME is the precise `llvm.*`
   used under ieee (and for f64 / generic). NATIVE-NAME (SPV fast f32), LIBDEVICE-BASE
   (PTX) and LIBDEVICE-FAST-BASE (PTX fast f32) select alternate callees; see
   %math-call-name."
  `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
     ,(format nil "Generates IR for ~a (~a; SPV-fast ~a; PTX ~a; PTX-fast ~a)." node-type intrinsic-name (or native-name "n/a") (or libdevice-base "n/a") (or libdevice-fast-base "n/a"))
     (multiple-value-bind (arg-val arg-loc) (generate-node-ir (slot-value node 'arg) builder module var-env di-builder di-scope location-map)
       (declare (ignore arg-loc))
       (let* ((arg-type-name (semantic-node-type (slot-value node 'arg)))
              (arg-crisp-type (%224-crisp-type-by-name arg-type-name))
              (arg-llvm-type (crisp-type-to-llvm-type arg-type-name module))
              (call-name (%math-call-name ,intrinsic-name ,native-name ,libdevice-base ,libdevice-fast-base
                                          1 (crisp-type-size arg-crisp-type))))
         (flet ((mk1 () (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                          (setf (cffi:mem-aref arr 'llvm-type-ref 0) arg-llvm-type)
                          arr)))
           (let ((f (llvm-get-named-function module call-name)))
             (when (cffi:null-pointer-p f)
                   (setf f (llvm-add-function module call-name
                                              (llvm-function-type arg-llvm-type (mk1) 1 nil))))
             (let* ((args-array (cffi:foreign-alloc 'llvm-value-ref :count 1))
                    (_ (setf (cffi:mem-aref args-array 'llvm-value-ref 0) arg-val))
                    ;; FMF under fast: no-op for native (already fast), but lets the
                    ;; precise-fallback ones (asin/acos/atan) hint approximation.
                    (inst (%apply-precision-fmf
                           (llvm-build-call2 builder
                                             (llvm-function-type arg-llvm-type (mk1) 1 nil)
                                             f args-array 1 "math_tmp")))
                    (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
               (declare (ignore _))
               (values inst di-location))))))))

;;                        node          llvm.*      SPV-fast(native_*)  PTX(__nv_*)  PTX-fast(__nv_fast_*)
(def-unary-math-codegen semantic-sin  "llvm.sin"  "native_sin"  "__nv_sin"  "__nv_fast_sin")
(def-unary-math-codegen semantic-cos  "llvm.cos"  "native_cos"  "__nv_cos"  "__nv_fast_cos")
(def-unary-math-codegen semantic-exp  "llvm.exp"  "native_exp"  "__nv_exp"  "__nv_fast_exp")
(def-unary-math-codegen semantic-log  "llvm.log"  "native_log"  "__nv_log"  "__nv_fast_log")
(def-unary-math-codegen semantic-log2 "llvm.log2" "native_log2" "__nv_log2" "__nv_fast_log2")
(def-unary-math-codegen semantic-tan  "llvm.tan"  "native_tan"  "__nv_tan"  "__nv_fast_tan")
;; No native_asin/acos/atan in OpenCL — precise ExtInst + FMF under fast on SPV.
;; No __nv_fast_* inverse-trig in libdevice either — precise __nv_* on PTX (both precisions).
(def-unary-math-codegen semantic-asin "llvm.asin" nil "__nv_asin")
(def-unary-math-codegen semantic-acos "llvm.acos" nil "__nv_acos")
(def-unary-math-codegen semantic-atan "llvm.atan" nil "__nv_atan")

(defmacro def-binary-math-codegen (node-type intrinsic-name &optional native-name libdevice-base libdevice-fast-base)
  "Endeavor 128: codegen for a binary FP math intrinsic (pow, atan2).
   Endeavour 224: the operand type is looked up by NAME (%224-crisp-type-by-name) -- in a template
   instance a member's FLOAT can be another package's symbol, and the EQ lookup gave NIL. Precise
   `llvm.*` under ieee; SPV fast f32 -> NATIVE-NAME (native_powr, base>=0); PTX ->
   libdevice LIBDEVICE-BASE; PTX fast f32 -> LIBDEVICE-FAST-BASE. See %math-call-name."
  `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
     ,(format nil "Generates IR for ~a (~a; SPV-fast ~a; PTX ~a; PTX-fast ~a)." node-type intrinsic-name (or native-name "n/a") (or libdevice-base "n/a") (or libdevice-fast-base "n/a"))
     (multiple-value-bind (lhs-val lhs-loc) (generate-node-ir (slot-value node 'left-arg) builder module var-env di-builder di-scope location-map)
       (declare (ignore lhs-loc))
       (multiple-value-bind (rhs-val rhs-loc) (generate-node-ir (slot-value node 'right-arg) builder module var-env di-builder di-scope location-map)
         (declare (ignore rhs-loc))
         (let* ((arg-type-name (semantic-node-type (slot-value node 'left-arg)))
                (arg-crisp-type (%224-crisp-type-by-name arg-type-name))
                (arg-llvm-type (crisp-type-to-llvm-type arg-type-name module))
                (call-name (%math-call-name ,intrinsic-name ,native-name ,libdevice-base ,libdevice-fast-base
                                            2 (crisp-type-size arg-crisp-type))))
           (flet ((mk-param-array ()
                    (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                      (setf (cffi:mem-aref arr 'llvm-type-ref 0) arg-llvm-type)
                      (setf (cffi:mem-aref arr 'llvm-type-ref 1) arg-llvm-type)
                      arr)))
             (let ((f (llvm-get-named-function module call-name)))
               (when (cffi:null-pointer-p f)
                     (setf f (llvm-add-function module call-name
                                                (llvm-function-type arg-llvm-type (mk-param-array) 2 nil))))
               (let* ((args-array (cffi:foreign-alloc 'llvm-value-ref :count 2))
                      (_  (setf (cffi:mem-aref args-array 'llvm-value-ref 0) lhs-val))
                      (__ (setf (cffi:mem-aref args-array 'llvm-value-ref 1) rhs-val))
                      (inst (%apply-precision-fmf
                             (llvm-build-call2 builder
                                               (llvm-function-type arg-llvm-type (mk-param-array) 2 nil)
                                               f args-array 2 "math_tmp")))
                      (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
                 (declare (ignore _ __))
                 (values inst di-location)))))))))

(def-binary-math-codegen semantic-pow   "llvm.pow"   "native_powr" "__nv_pow"   "__nv_fast_pow")
;; No native_atan2 / __nv_fast_atan2 — precise on both targets.
(def-binary-math-codegen semantic-atan2 "llvm.atan2" nil           "__nv_atan2")
;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 170: hardware-supported math ops -- lowering.
;;;
;;; Every op is one semantic-hw-op node; %hw-lower dispatches on its OP symbol.  Backend notes that
;;; the probes established (see the endeavour doc): llvm.fma is the GUARANTEED-fused intrinsic on
;;; both targets; PTX has native *.approx instructions reached by the afn flag alone (sin/cos/rsqrt/
;;; rcp/ex2), needing no libdevice; SPIR-V maps min/max/add.sat and the native_* builtins cleanly.
;;; ---------------------------------------------------------------------------------------------

;; src/codegen.lisp
(defun %hw-llvm-int-type (bits)
  "The LLVM integer type of BITS (8/16/32/64) bits."
  (ecase bits
    (8 (llvm-int8-type)) (16 (llvm-int16-type)) (32 (llvm-int32-type)) (64 (llvm-int64-type))))

;; src/codegen.lisp
(defun %hw-intrinsic-suffix (cat bits lanes base-name)
  "LLVM intrinsic overload suffix for an element of CAT/BITS (BASE-NAME tells half from bfloat16),
   with LANES lanes or NIL: f32, bf16, i8, v4f32, v4i8 ..."
  (let ((elem (if (eq cat :float)
                  (if (string= base-name "BFLOAT16") "bf16" (format nil "f~a" bits))
                  (format nil "i~a" bits))))
    (if lanes (format nil "v~a~a" lanes elem) elem)))

;; src/codegen.lisp
(defun %hw-type-suffix (type-name)
  "LLVM intrinsic overload suffix for the Crisp scalar or device-vector TYPE-NAME."
  (multiple-value-bind (cat bits lanes base) (%hw-type-parts type-name)
    (%hw-intrinsic-suffix cat bits lanes base)))

;; src/codegen.lisp
(defun %hw-call (builder module name ret-type args &optional (label "hw_tmp"))
  "Declare (once) the function NAME : RET-TYPE(types of ARGS) and build a call to it with ARGS."
  (let ((n (length args)))
    (cffi:with-foreign-objects ((ptypes :pointer (max 1 n)) (avals :pointer (max 1 n)))
      (loop for i from 0 for v in args
            do (setf (cffi:mem-aref ptypes :pointer i) (llvm-type-of v)
                     (cffi:mem-aref avals :pointer i) v))
      (let* ((fnty (crisp.llvm-bindings::llvm-function-type ret-type ptypes n nil))
             (existing (crisp.llvm-bindings::llvm-get-named-function module name))
             (fn (if (cffi:null-pointer-p existing)
                     (crisp.llvm-bindings::llvm-add-function module name fnty)
                     existing)))
        (log:debug "%hw-call: ~a (~a args)" name n)
        (crisp.llvm-bindings::llvm-build-call2 builder fnty fn avals n label)))))

;; src/codegen.lisp
(defun %hw-intrinsic (builder module base type-name &rest args)
  "Call the overloaded intrinsic llvm.BASE.<suffix of TYPE-NAME> (returning TYPE-NAME's LLVM type)."
  (%hw-call builder module (format nil "llvm.~a.~a" base (%hw-type-suffix type-name))
            (crisp-type-to-llvm-type type-name module) args))

;; src/codegen.lisp
(defun %hw-widen (builder module value from-type to-type)
  "Widen VALUE from FROM-TYPE to TO-TYPE (same family and lane count): fpext for floats, sext for
   a signed source, zext for an unsigned source. Identity when the widths match."
  (multiple-value-bind (from-cat from-bits) (%hw-type-parts from-type)
    (multiple-value-bind (to-cat to-bits) (%hw-type-parts to-type)
      (declare (ignore to-cat))
      (let ((to-llvm (crisp-type-to-llvm-type to-type module)))
        (cond ((= from-bits to-bits) value)
              ((eq from-cat :float) (llvm-build-fp-ext builder value to-llvm "hw_fpext"))
              ((eq from-cat :signed-int) (llvm-build-sext builder value to-llvm "hw_sext"))
              (t (llvm-build-zext builder value to-llvm "hw_zext")))))))

;; src/codegen.lisp
(defun %hw-splat (builder elem-const lanes llvm-type)
  "ELEM-CONST as a value of LLVM-TYPE: the constant itself for a scalar (LANES NIL), else a vector
   with ELEM-CONST in every lane (insert-element on constants folds to a constant vector)."
  (if (null lanes)
      elem-const
      (let ((v (llvm-get-undef llvm-type)))
        (dotimes (i lanes v)
          (setf v (llvm-build-insert-element builder v elem-const
                                             (llvm-const-int (llvm-int32-type) i 0) "hw_splat"))))))

;; src/codegen.lisp
(defun %hw-float-const (builder module type-name value)
  "VALUE as a constant of float scalar/vector TYPE-NAME."
  (multiple-value-bind (cat bits lanes base) (%hw-type-parts type-name)
    (declare (ignore cat))
    (let ((elem-llvm (cond ((string= base "BFLOAT16") (llvm-bfloat-type))
                           ((= bits 16) (llvm-half-type))
                           ((= bits 32) (llvm-float-type))
                           (t (llvm-double-type)))))
      (%hw-splat builder (llvm-const-real elem-llvm (coerce value 'double-float)) lanes
                 (crisp-type-to-llvm-type type-name module)))))

;; src/codegen.lisp
(defun %hw-approx-flags (inst)
  "Stamp the approximate-function fast-math flag on INST (all flags under :fast precision).
   Endeavour 170: the *-approx ops grant approximation in EVERY precision context. Returns INST."
  (when (and inst (not (cffi:null-pointer-p inst))
             (/= 0 (llvm-can-value-use-fast-math-flags inst)))
    (llvm-set-fast-math-flags inst (if (eq *math-precision* :fast)
                                       +llvm-fast-math-all+
                                       +llvm-fast-math-approx-func+)))
  inst)

;; src/codegen.lisp
(defgeneric %hw-lower (op builder module arg-vals arg-types result-type)
  (:documentation "Endeavour 170: emit the IR for hardware math OP. ARG-VALS are the argument LLVM
   values, ARG-TYPES their Crisp types, RESULT-TYPE the node's type. Returns the result value."))

;; src/codegen.lisp
(defmethod generate-node-ir ((node semantic-hw-op) builder module var-env di-builder di-scope location-map)
  "Generates IR for an endeavour-170 hardware math op by dispatching %hw-lower on its op."
  (let* ((args (semantic-hw-op-args node))
         (arg-vals (mapcar (lambda (a)
                             (extract-primary-value
                              builder
                              (generate-node-ir a builder module var-env di-builder di-scope location-map)
                              (semantic-node-type a)))
                           args))
         (arg-types (mapcar #'get-single-value-type args))
         (op (semantic-hw-op-op node))
         (result (%hw-lower op builder module arg-vals arg-types (semantic-hw-op-type node))))
    (log:debug "generate-node-ir semantic-hw-op: ~a ~a -> ~a" op arg-types (semantic-hw-op-type node))
    (values result (%attach-debug-loc result node module di-builder di-scope location-map))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-fma)) builder module arg-vals arg-types result-type)
  "op-fma: widen a and b to the accumulator's type, then ONE llvm.fma call (guaranteed fused; never
   llvm.fmuladd, and no fast-math flags -- the op means the same in every precision context)."
  (destructuring-bind (a b c) arg-vals
    (destructuring-bind (a-type b-type c-type) arg-types
      (%hw-intrinsic builder module "fma" result-type
                     (%hw-widen builder module a a-type c-type)
                     (%hw-widen builder module b b-type c-type)
                     c))))

;; src/codegen.lisp
(defun %hw-int-llvm-type (bits lanes)
  "LLVM integer type of BITS bits, as a LANES-lane vector when LANES is non-NIL."
  (let ((elem (%hw-llvm-int-type bits)))
    (if lanes (llvm-vector-type elem lanes) elem)))

;; src/codegen.lisp
(defun %hw-int-const (builder bits lanes value signed-p)
  "Integer VALUE as a constant of BITS bits (a LANES-lane splat when LANES is non-NIL)."
  (%hw-splat builder
             (llvm-const-int (%hw-llvm-int-type bits) (ldb (byte 64 0) value) (if signed-p 1 0))
             lanes
             (%hw-int-llvm-type bits lanes)))

;; src/codegen.lisp
(defun %hw-int-intrinsic (builder module base cat bits lanes &rest args)
  "Call the integer intrinsic llvm.<s|u>BASE.<iBITS or vLANESiBITS> (signedness from CAT),
   returning that integer type. E.g. BASE \"min\" -> llvm.smin.i32 / llvm.umin.v4i8."
  (%hw-call builder module
            (format nil "llvm.~a~a.~a" (if (eq cat :signed-int) "s" "u") base
                    (%hw-intrinsic-suffix cat bits lanes nil))
            (%hw-int-llvm-type bits lanes)
            args))

;; src/codegen.lisp
(defun %hw-abs-diff-value (builder module a b a-type)
  "|a - b| as an unsigned value of A-TYPE's width: max(a,b) - min(a,b) with the signed or unsigned
   min/max intrinsics (branch-free). The wrapping subtraction is exact because the true difference
   always fits the unsigned result type."
  (multiple-value-bind (cat bits lanes) (%hw-type-parts a-type)
    (llvm-build-sub builder
                    (%hw-int-intrinsic builder module "max" cat bits lanes a b)
                    (%hw-int-intrinsic builder module "min" cat bits lanes a b)
                    "hw_absdiff")))

;; src/codegen.lisp
(defun %hw-via-float (builder module x x-type fn)
  "Call FN with (value type) of X as a float -- fpext from half / bfloat16 first -- and return FN's
   result converted back to X-TYPE. Used by the library-routed *-approx ops, whose callees are
   f32 / f64 only."
  (multiple-value-bind (cat bits) (%hw-type-parts x-type)
    (declare (ignore cat))
    (if (/= bits 16)
        (funcall fn x x-type)
        (let* ((float-type (%hw-type-named "FLOAT" nil))
               (wide (llvm-build-fp-ext builder x (crisp-type-to-llvm-type float-type module) "hw_fpext"))
               (r (funcall fn wide float-type)))
          (llvm-build-fp-trunc builder r (crisp-type-to-llvm-type x-type module) "hw_fptrunc")))))

;; src/codegen.lisp
(defun %hw-approx-transcendental (builder module x x-type base native libdevice libdevice-fast)
  "Lower an approximate transcendental (BASE is \"sin\", \"cos\" or \"log2\") of float X.
   PTX f32 sin/cos: the llvm intrinsic + afn, which llc lowers to the NATIVE sin.approx.f32 /
   cos.approx.f32 instruction (probed; no libdevice). Everything else: the endeavour-128
   fast-precision callee (%math-call-name with precision bound to :fast): SPV f32 -> OpenCL
   native_*, PTX -> libdevice __nv_fast_*f / __nv_*, otherwise the llvm intrinsic. The afn flag is
   stamped in every case (the op grants approximation in every precision context)."
  (%hw-via-float
   builder module x x-type
   (lambda (xv xt)
     (multiple-value-bind (cat bits) (%hw-type-parts xt)
       (declare (ignore cat))
       (let* ((ty (crisp-type-to-llvm-type xt module))
              (name (if (and (eq *target-backend* :ptx) (= bits 32)
                             (member base '("sin" "cos") :test #'string=))
                        (format nil "llvm.~a.f32" base)
                        (let ((*math-precision* :fast))
                          (%math-call-name (format nil "llvm.~a" base) native libdevice libdevice-fast 1 bits)))))
         (log:debug "%hw-approx-transcendental: ~a ~a-bit on ~a -> ~a" base bits *target-backend* name)
         (%hw-approx-flags (%hw-call builder module name ty (list xv))))))))

;;; --- per-op lowering -------------------------------------------------------------------------

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-saturate)) builder module arg-vals arg-types result-type)
  "op-saturate: minnum(maxnum(x, 0), 1). maxnum returns the non-NaN operand, so a NaN input
   saturates to 0.0 (endeavour 170 decision D6)."
  (let* ((x (first arg-vals))
         (lo (%hw-intrinsic builder module "maxnum" result-type x (%hw-float-const builder module result-type 0.0))))
    (%hw-intrinsic builder module "minnum" result-type lo (%hw-float-const builder module result-type 1.0))))

;; src/codegen.lisp
;;;; ----------------------------------------------------------------------
;;;; Endeavour 203 -- to-sat
;;;; See tests/spec/203-accum-types/accum-types.md.
;;;; ----------------------------------------------------------------------

(defmethod %hw-lower ((op (eql '%to-sat)) builder module arg-vals arg-types result-type)
  "to-sat: llvm.rint, which is nearest with ties to even in the default rounding mode, then
   llvm.fpto[su]i.sat, which clamps to the target's range and sends NaN to 0."
  (let* ((source (first arg-types))
         (prim (get-type-base result-type))
         (rounded (%hw-intrinsic builder module "rint" source (first arg-vals))))
    (multiple-value-bind (cat bits) (%hw-type-parts prim)
      (%hw-call builder module
                (format nil "llvm.fpto~ai.sat.i~a.~a" (if (eq cat :signed-int) "s" "u") bits (%hw-type-suffix source))
                (crisp-type-to-llvm-type prim module) (list rounded) "to_sat"))))

(defmethod %hw-lower ((op (eql 'op-imad)) builder module arg-vals arg-types result-type)
  "op-imad: widen a and b to the accumulator's type (sext / zext), multiply, add c. Wraps in c's
   type like ordinary integer arithmetic."
  (declare (ignore result-type))
  (destructuring-bind (a b c) arg-vals
    (destructuring-bind (a-type b-type c-type) arg-types
      (llvm-build-add builder
                      (llvm-build-mul builder
                                      (%hw-widen builder module a a-type c-type)
                                      (%hw-widen builder module b b-type c-type)
                                      "hw_imad_mul")
                      c "hw_imad"))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-imad-sat)) builder module arg-vals arg-types result-type)
  "op-imad-sat, reading (a) of the endeavour doc: the EXACT a*b+c, clamped once to c's range.
   W = max(2 * width(a), width(c)) bits (<= 64; the analyzer refuses 64-bit multipliers). a and b
   are extended to W, so their product is exact; c is extended to W; a saturating add in W is then
   the exact sum clamped to W's range; finally, if W is wider than c, clamp to c's range and
   truncate."
  (declare (ignore result-type))
  (destructuring-bind (a b c) arg-vals
    (destructuring-bind (a-type b-type c-type) arg-types
      (declare (ignore b-type))
      (multiple-value-bind (cat a-bits lanes) (%hw-type-parts a-type)
        (multiple-value-bind (c-cat c-bits) (%hw-type-parts c-type)
          (declare (ignore c-cat))
          (let* ((signed-p (eq cat :signed-int))
                 (w (max (* 2 a-bits) c-bits))
                 (wty (%hw-int-llvm-type w lanes))
                 (ext (lambda (v from-bits)
                        (cond ((= from-bits w) v)
                              (signed-p (llvm-build-sext builder v wty "hw_sext"))
                              (t (llvm-build-zext builder v wty "hw_zext")))))
                 (prod (llvm-build-mul builder (funcall ext a a-bits) (funcall ext b a-bits) "hw_sat_mul"))
                 (sum (%hw-int-intrinsic builder module "add.sat" cat w lanes prod (funcall ext c c-bits))))
            (log:debug "op-imad-sat lowering: ~a*~a+~a in W=~a bits" a-type a-type c-type w)
            (if (= w c-bits)
                sum
                (let* ((c-max (if signed-p (1- (expt 2 (1- c-bits))) (1- (expt 2 c-bits))))
                       (c-min (if signed-p (- (expt 2 (1- c-bits))) 0))
                       (clamped (%hw-int-intrinsic builder module "min" cat w lanes sum
                                                   (%hw-int-const builder w lanes c-max signed-p)))
                       (clamped (if signed-p
                                    (%hw-int-intrinsic builder module "max" cat w lanes clamped
                                                       (%hw-int-const builder w lanes c-min t))
                                    clamped)))
                  (llvm-build-trunc builder clamped (%hw-int-llvm-type c-bits lanes) "hw_sat_trunc")))))))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-abs-diff)) builder module arg-vals arg-types result-type)
  "op-abs-diff: |a - b| as the unsigned counterpart of a's type (A4)."
  (declare (ignore result-type))
  (%hw-abs-diff-value builder module (first arg-vals) (second arg-vals) (first arg-types)))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-abs-diff-add)) builder module arg-vals arg-types result-type)
  "op-abs-diff-add: |a - b| (unsigned), zero-extended to c's width, plus c."
  (destructuring-bind (a b c) arg-vals
    (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
      (declare (ignore cat))
      (multiple-value-bind (c-cat c-bits) (%hw-type-parts result-type)
        (declare (ignore c-cat))
        (let* ((d (%hw-abs-diff-value builder module a b (first arg-types)))
               (d (if (= c-bits bits) d (llvm-build-zext builder d (%hw-int-llvm-type c-bits lanes) "hw_zext"))))
          (llvm-build-add builder d c "hw_absdiffadd"))))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-sad)) builder module arg-vals arg-types result-type)
  "op-sad: per-lane |a_i - b_i| (unsigned), zero-extended to c's width, summed lane by lane into c.
   Lane extraction (not llvm.vector.reduce.add) keeps the IR in forms both translators accept."
  (destructuring-bind (a b c) arg-vals
    (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
      (declare (ignore cat bits))
      (multiple-value-bind (c-cat c-bits) (%hw-type-parts result-type)
        (declare (ignore c-cat))
        (let* ((d (%hw-abs-diff-value builder module a b (first arg-types)))
               (d (llvm-build-zext builder d (%hw-int-llvm-type c-bits lanes) "hw_zext"))
               (sum c))
          (dotimes (i lanes sum)
            (setf sum (llvm-build-add builder sum
                                      (llvm-build-extract-element builder d (llvm-const-int (llvm-int32-type) i 0) "hw_lane")
                                      "hw_sad"))))))))

;; src/codegen.lisp
(defun %hw-lower-min-max-3 (builder module arg-vals type-name float-base int-base)
  "Shared op-min3 / op-max3 lowering: f(f(a, b), c) with minnum/maxnum for floats and
   smin/umin (smax/umax) for integers."
  (destructuring-bind (a b c) arg-vals
    (multiple-value-bind (cat bits lanes) (%hw-type-parts type-name)
      (flet ((f (x y)
               (if (eq cat :float)
                   (%hw-intrinsic builder module float-base type-name x y)
                   (%hw-int-intrinsic builder module int-base cat bits lanes x y))))
        (f (f a b) c)))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-min3)) builder module arg-vals arg-types result-type)
  "op-min3: minnum (floats; returns the non-NaN operand) or smin/umin (integers)."
  (declare (ignore arg-types))
  (%hw-lower-min-max-3 builder module arg-vals result-type "minnum" "min"))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-max3)) builder module arg-vals arg-types result-type)
  "op-max3: maxnum (floats; returns the non-NaN operand) or smax/umax (integers)."
  (declare (ignore arg-types))
  (%hw-lower-min-max-3 builder module arg-vals result-type "maxnum" "max"))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-rsqrt-approx)) builder module arg-vals arg-types result-type)
  "op-rsqrt-approx: 1.0 / sqrt(x) with the afn flag on both instructions. On PTX llc fuses this
   into the native rsqrt.approx.f32 (probed); elsewhere it is an exact-ish value, which the op permits."
  (declare (ignore arg-types))
  (let ((s (%hw-approx-flags (%hw-intrinsic builder module "sqrt" result-type (first arg-vals)))))
    (%hw-approx-flags (llvm-build-fdiv builder (%hw-float-const builder module result-type 1.0) s "hw_rsqrt"))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-rcp-approx)) builder module arg-vals arg-types result-type)
  "op-rcp-approx: 1.0 / x with the afn flag (PTX: native rcp.approx.f32, probed)."
  (declare (ignore arg-types))
  (%hw-approx-flags (llvm-build-fdiv builder (%hw-float-const builder module result-type 1.0)
                                     (first arg-vals) "hw_rcp")))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-exp2-approx)) builder module arg-vals arg-types result-type)
  "op-exp2-approx: llvm.exp2 + afn (PTX f32/f16: native ex2.approx, probed). PTX f64 has no native
   lowering (llc: no libcall for fexp2), so it calls libdevice __nv_exp2."
  (declare (ignore arg-types))
  (multiple-value-bind (cat bits) (%hw-type-parts result-type)
    (declare (ignore cat))
    (if (and (eq *target-backend* :ptx) (= bits 64))
        (%hw-call builder module "__nv_exp2" (crisp-type-to-llvm-type result-type module) (list (first arg-vals)))
        (%hw-approx-flags (%hw-intrinsic builder module "exp2" result-type (first arg-vals))))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-log2-approx)) builder module arg-vals arg-types result-type)
  "op-log2-approx: the fast-precision log2 callee (SPV native_log2, PTX __nv_fast_log2f) + afn."
  (declare (ignore arg-types))
  (%hw-approx-transcendental builder module (first arg-vals) result-type
                             "log2" "native_log2" "__nv_log2" "__nv_fast_log2"))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-sin-approx)) builder module arg-vals arg-types result-type)
  "op-sin-approx: PTX f32 native sin.approx; else the fast-precision sin callee; afn flag."
  (declare (ignore arg-types))
  (%hw-approx-transcendental builder module (first arg-vals) result-type
                             "sin" "native_sin" "__nv_sin" "__nv_fast_sin"))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-cos-approx)) builder module arg-vals arg-types result-type)
  "op-cos-approx: PTX f32 native cos.approx; else the fast-precision cos callee; afn flag."
  (declare (ignore arg-types))
  (%hw-approx-transcendental builder module (first arg-vals) result-type
                             "cos" "native_cos" "__nv_cos" "__nv_fast_cos"))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql 'op-sincos-approx)) builder module arg-vals arg-types result-type)
  "op-sincos-approx: both approximations, packed into the two-value aggregate a multi-value
   return uses (so `(let ((s c (op-sincos-approx x))) ...)` destructures it). RESULT-TYPE is the
   list (T T)."
  (let* ((x (first arg-vals))
         (x-type (first arg-types))
         (s (%hw-approx-transcendental builder module x x-type "sin" "native_sin" "__nv_sin" "__nv_fast_sin"))
         (c (%hw-approx-transcendental builder module x x-type "cos" "native_cos" "__nv_cos" "__nv_fast_cos"))
         (agg (llvm-get-undef (get-llvm-return-type module result-type))))
    (setf agg (llvm-build-insert-value builder agg s 0 "hw_sincos_0"))
    (llvm-build-insert-value builder agg c 1 "hw_sincos_1")))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql '%hw-sat-interior)) builder module arg-vals arg-types result-type)
  "Internal AD helper: 1.0 where integer R lies strictly inside its type's range, else 0.0, as
   RESULT-TYPE (float / floatN). Used as the gradient mask for op-imad-sat."
  (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
    (let* ((r (first arg-vals))
           (signed-p (eq cat :signed-int))
           (hi (if signed-p (1- (expt 2 (1- bits))) (1- (expt 2 bits))))
           (lo (if signed-p (- (expt 2 (1- bits))) 0))
           (above (llvm-build-icmp builder (if signed-p +llvm-int-sgt+ +llvm-int-ugt+)
                                   r (%hw-int-const builder bits lanes lo signed-p) "hw_above_min"))
           (below (llvm-build-icmp builder (if signed-p +llvm-int-slt+ +llvm-int-ult+)
                                   r (%hw-int-const builder bits lanes hi signed-p) "hw_below_max"))
           (inside (crisp.llvm-bindings::llvm-build-and builder above below "hw_interior")))
      (llvm-build-ui-to-fp builder inside (crisp-type-to-llvm-type result-type module) "hw_mask"))))

;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 185 (math-ops): lowering.  Integer floor / ceil / round, popcount, ash and float mod go
;;; through internal noinline helpers (%185-helper-call / %185-divmod-helper): INLINE in a kernel body
;;; the BMG stored nothing / gave a wrong lane / failed zeModuleCreate -- BUG 120, open.
;;; ---------------------------------------------------------------------------------------------

(defun %185-int-divmod (builder module mode a b type-name)
  "Integer division of A by B (both TYPE-NAME) rounded per MODE (:trunc :floor :ceil :round, the
   last ties-to-even).  Returns (values quotient remainder) with remainder = a - q*b.
   Branch-free, written as integer arithmetic (sign masks from arithmetic shifts, a borrow bit for
   the unsigned compare); InstCombine is free to re-form icmp/select from it.
   OPEN (BUG 120): on the BMG, four of these written INLINE in one kernel and SLP-vectorized at -O3
   into <4 x i32> / <4 x i1> ran and stored nothing -- the IR and SPIR-V look correct, and the same
   code through a helper function is right.  Not yet understood."
  (multiple-value-bind (cat bits) (%hw-type-parts type-name)
    (let* ((unsigned-p (eq cat :unsigned-int))
           (ity (crisp-type-to-llvm-type type-name module))
           (k (lambda (v) (llvm-const-int ity (ldb (byte 64 0) v) (if (minusp v) 1 0))))
           (zero (funcall k 0))
           (one (funcall k 1))
           (top (funcall k (1- bits)))
           (q0 (if unsigned-p (llvm-build-udiv builder a b "idiv_q0") (llvm-build-sdiv builder a b "idiv_q0")))
           (r0 (if unsigned-p
                   (crisp.llvm-bindings::llvm-build-urem builder a b "idiv_r0")
                   (crisp.llvm-bindings::llvm-build-srem builder a b "idiv_r0"))))
      (labels ((add (x y) (llvm-build-add builder x y "idiv_add"))
               (sub (x y) (llvm-build-sub builder x y "idiv_sub"))
               (bxor (x y) (crisp.llvm-bindings::llvm-build-xor builder x y "idiv_xor"))
               (band (x y) (crisp.llvm-bindings::llvm-build-and builder x y "idiv_and"))
               (bor (x y) (crisp.llvm-bindings::llvm-build-or builder x y "idiv_or"))
               (bnot (x) (crisp.llvm-bindings::llvm-build-not builder x "idiv_not"))
               (sign-mask (x) (crisp.llvm-bindings::llvm-build-a-shr builder x top "idiv_sm")) ; 0 or -1
               (top-bit (x) (crisp.llvm-bindings::llvm-build-l-shr builder x top "idiv_tb"))                       ; 0 or 1
               (nonzero (x) (top-bit (bor x (sub zero x))))                                   ; 1 iff x /= 0
               (absval (x) (let ((m (sign-mask x))) (sub (bxor x m) m)))
               (remainder (q) (sub a (llvm-build-mul builder q b "idiv_qb"))))
        (let ((q (ecase mode
                   (:trunc q0)
                   (:floor
                    (if unsigned-p
                        q0
                        ;; r0 /= 0 and sign(r0) /= sign(b): truncation rounded UP, so subtract 1
                        (sub q0 (band (nonzero r0) (sign-mask (bxor r0 b))))))
                   (:ceil
                    (if unsigned-p
                        (add q0 (nonzero r0))
                        ;; r0 /= 0 and same signs: truncation rounded DOWN, so add 1
                        (add q0 (band (nonzero r0) (add (sign-mask (bxor r0 b)) one)))))
                   (:round
                    ;; |r0| against |b| - |r0| (no overflow: |r0| < |b|), compared UNSIGNED
                    (let* ((abs-r (if unsigned-p r0 (absval r0)))
                           (abs-b (if unsigned-p b (absval b)))
                           (rest (sub abs-b abs-r))
                           (diff (sub rest abs-r))
                           ;; borrow of rest - abs-r, i.e. abs-r > rest (unsigned)
                           (gt (top-bit (bor (band (bnot rest) abs-r) (band (bnot (bxor rest abs-r)) diff))))
                           (eq (sub one (nonzero (bxor rest abs-r))))
                           (up (bor gt (band eq (band q0 one)))))                             ; 0 or 1
                      (if unsigned-p
                          (add q0 up)
                          ;; move AWAY from zero: +up for a non-negative exact quotient, -up otherwise
                          (let ((s (sign-mask (bxor a b))))
                            (add q0 (sub (bxor up s) s)))))))))
          (values q (if (eq mode :trunc) r0 (remainder q))))))))

(defun %185-divmod-helper (module mode type-name two-values-p)
  "The internal helper function computing integer division MODE on TYPE-NAME, returning the
   quotient, or {quotient, remainder} when TWO-VALUES-P.  Created on first use in MODULE:
   internal linkage, SPIR_FUNC on SPIR-V, inlinable on every backend.  Its body is %185-int-divmod.
   BUG 120 (2026-12-31): no longer noinline on SPIR-V -- the BMG miscompile it worked around does not
   reproduce on Intel driver 32.0.101.9261, and as a stack call it cost every BMG integer division.
   Nor on PTX (same day, H100 A/B): the 185 integer-division specs pass inlined, and a floor / round
   division micro-benchmark ran 887 -> 713 us (-20%)."
  (let* ((name (format nil "__crisp_idiv_~(~a~)_~(~a~)~:[~;_qr~]" mode type-name two-values-p))
         (existing (crisp.llvm-bindings::llvm-get-named-function module name)))
    (if (not (cffi:null-pointer-p existing))
        existing
        (let* ((ity (crisp-type-to-llvm-type type-name module))
               (ret-type (if two-values-p (get-llvm-return-type module (list type-name type-name)) ity))
               (fn (cffi:with-foreign-objects ((ptypes :pointer 2))
                     (setf (cffi:mem-aref ptypes :pointer 0) ity
                           (cffi:mem-aref ptypes :pointer 1) ity)
                     (crisp.llvm-bindings::llvm-add-function
                      module name (crisp.llvm-bindings::llvm-function-type ret-type ptypes 2 nil))))
               (tmp (llvm-create-builder)))
          (log:debug "%185-divmod-helper: creating ~a (inlinable, backend ~a)" name *target-backend*)
          (crisp.llvm-bindings::llvm-set-linkage fn 8)                 ; LLVMInternalLinkage
          (when (eq *target-backend* :spirv)
            (llvm-set-function-call-conv fn 75))                      ; SPIR_FUNC
          (unwind-protect
               (progn
                 (llvm-position-builder-at-end tmp (llvm-append-basic-block fn "entry"))
                 (multiple-value-bind (q r)
                     (%185-int-divmod tmp module mode
                                      (crisp.llvm-bindings::llvm-get-param fn 0)
                                      (crisp.llvm-bindings::llvm-get-param fn 1)
                                      type-name)
                   (llvm-build-ret tmp (if two-values-p
                                           (let ((agg (llvm-get-undef ret-type)))
                                             (setf agg (llvm-build-insert-value tmp agg q 0 "idivmod_q"))
                                             (llvm-build-insert-value tmp agg r 1 "idivmod_r"))
                                           q))))
            (llvm-dispose-builder tmp))
          fn))))

(defun %185-lower-divmod (builder module mode arg-vals arg-types result-type two-values-p)
  "Shared %hw-lower body for the endeavour-185 integer division ops.  :trunc is inline; floor /
   ceil / round call their helper (BUG 120 workaround, see %185-divmod-helper)."
  (if (eq mode :trunc)
      (multiple-value-bind (q r) (%185-int-divmod builder module mode (first arg-vals) (second arg-vals) (first arg-types))
        (if two-values-p
            (let ((agg (llvm-get-undef (get-llvm-return-type module result-type))))
              (setf agg (llvm-build-insert-value builder agg q 0 "idivmod_q"))
              (llvm-build-insert-value builder agg r 1 "idivmod_r"))
            q))
      (let* ((fn (%185-divmod-helper module mode (first arg-types) two-values-p))
             (ret-type (if two-values-p
                           (get-llvm-return-type module result-type)
                           (crisp-type-to-llvm-type (first arg-types) module)))
             (call (cffi:with-foreign-objects ((ptypes :pointer 2) (avals :pointer 2))
                     (loop for i from 0 for v in arg-vals
                           do (setf (cffi:mem-aref ptypes :pointer i) (llvm-type-of v)
                                    (cffi:mem-aref avals :pointer i) v))
                     (crisp.llvm-bindings::llvm-build-call2
                      builder (crisp.llvm-bindings::llvm-function-type ret-type ptypes 2 nil)
                      fn avals 2 "idiv_call"))))
        (%propagate-callee-cc-to-call call fn)
        call)))

(defmethod %hw-lower ((op (eql '%185-idiv-floor)) builder module arg-vals arg-types result-type)
  "(floor a b) on integers, quotient only (endeavour 185)."
  (%185-lower-divmod builder module :floor arg-vals arg-types result-type nil))

(defmethod %hw-lower ((op (eql '%185-idiv-ceil)) builder module arg-vals arg-types result-type)
  "(ceil a b) on integers, quotient only (endeavour 185)."
  (%185-lower-divmod builder module :ceil arg-vals arg-types result-type nil))

(defmethod %hw-lower ((op (eql '%185-idiv-round)) builder module arg-vals arg-types result-type)
  "(round a b) on integers, quotient only, ties to even (endeavour 185)."
  (%185-lower-divmod builder module :round arg-vals arg-types result-type nil))

(defmethod %hw-lower ((op (eql '%185-idivmod-trunc)) builder module arg-vals arg-types result-type)
  "(let ((q r (/ a b))) ...) on integers: quotient and remainder (endeavour 185)."
  (%185-lower-divmod builder module :trunc arg-vals arg-types result-type t))

(defmethod %hw-lower ((op (eql '%185-idivmod-floor)) builder module arg-vals arg-types result-type)
  "(let ((q r (floor a b))) ...) on integers (endeavour 185)."
  (%185-lower-divmod builder module :floor arg-vals arg-types result-type t))

(defmethod %hw-lower ((op (eql '%185-idivmod-ceil)) builder module arg-vals arg-types result-type)
  "(let ((q r (ceil a b))) ...) on integers (endeavour 185)."
  (%185-lower-divmod builder module :ceil arg-vals arg-types result-type t))

(defmethod %hw-lower ((op (eql '%185-idivmod-round)) builder module arg-vals arg-types result-type)
  "(let ((q r (round a b))) ...) on integers, ties to even (endeavour 185)."
  (%185-lower-divmod builder module :round arg-vals arg-types result-type t))

(defun %185-lower-fp-to-int (builder module base arg-vals arg-types result-type)
  "llvm.BASE (floor / ceil / rint) on the float argument, then fptosi to RESULT-TYPE."
  (let ((rounded (%hw-intrinsic builder module base (first arg-types) (first arg-vals))))
    (llvm-build-fp-to-si builder rounded (crisp-type-to-llvm-type result-type module) "fp_round_int")))

(defmethod %hw-lower ((op (eql '%185-fp-floor-int)) builder module arg-vals arg-types result-type)
  "(floor x) on a float: toward -infinity, then to int (endeavour 185)."
  (%185-lower-fp-to-int builder module "floor" arg-vals arg-types result-type))

(defmethod %hw-lower ((op (eql '%185-fp-ceil-int)) builder module arg-vals arg-types result-type)
  "(ceil x) on a float: toward +infinity, then to int (endeavour 185)."
  (%185-lower-fp-to-int builder module "ceil" arg-vals arg-types result-type))

(defmethod %hw-lower ((op (eql '%185-fp-round-int)) builder module arg-vals arg-types result-type)
  "(round x) on a float: nearest, ties to even (llvm.rint in the default rounding mode), then to int."
  (%185-lower-fp-to-int builder module "rint" arg-vals arg-types result-type))

(defun %185-sqrt-call (builder module x type-name)
  "sqrt of X (float / double scalar) through the transcendental callee selection: llvm.sqrt under
   ieee on both backends (NVPTX: sqrt.rn; no libdevice); native_sqrt under fast on SPIR-V; fast
   flags (afn -> sqrt.approx) under fast on PTX."
  (multiple-value-bind (cat bits) (%hw-type-parts type-name)
    (declare (ignore cat))
    (%apply-precision-fmf
     (%hw-call builder module (%math-call-name "llvm.sqrt" "native_sqrt" nil nil 1 bits)
               (crisp-type-to-llvm-type type-name module) (list x) "sqrt_tmp"))))

(defmethod %hw-lower ((op (eql '%185-sqrt)) builder module arg-vals arg-types result-type)
  "sqrt (endeavour 185): see %185-sqrt-call."
  (declare (ignore result-type))
  (%185-sqrt-call builder module (first arg-vals) (first arg-types)))

(defmethod %hw-lower ((op (eql '%185-rsqrt)) builder module arg-vals arg-types result-type)
  "rsqrt (endeavour 185, D4): ieee -> 1/sqrt(x), each step correctly rounded; fast -> the
   approximate hardware instruction (op-rsqrt-approx's lowering)."
  (if (eq *math-precision* :fast)
      (%hw-lower 'op-rsqrt-approx builder module arg-vals arg-types result-type)
      (%apply-precision-fmf
       (llvm-build-fdiv builder (%hw-float-const builder module (first arg-types) 1.0)
                        (%185-sqrt-call builder module (first arg-vals) (first arg-types)) "rsqrt_tmp"))))

(defmethod %hw-lower ((op (eql '%185-abs)) builder module arg-vals arg-types result-type)
  "abs (endeavour 185): llvm.fabs for floats, llvm.abs (INT_MIN stays INT_MIN) for signed
   integers, the value itself for unsigned."
  (declare (ignore result-type))
  (let ((x (first arg-vals)) (type-name (first arg-types)))
    (multiple-value-bind (cat bits lanes) (%hw-type-parts type-name)
      (ecase cat
        (:float (%hw-intrinsic builder module "fabs" type-name x))
        (:signed-int
         (%hw-call builder module (format nil "llvm.abs.~a" (%hw-intrinsic-suffix cat bits lanes nil))
                   (%hw-int-llvm-type bits lanes) (list x (llvm-const-int (llvm-int1-type) 0 0)) "abs_tmp"))
        (:unsigned-int x)))))

(defmethod %hw-lower ((op (eql '%185-clamp)) builder module arg-vals arg-types result-type)
  "clamp (endeavour 185): min(max(x, lo), hi) -- llvm.maxnum / minnum for floats, smax / smin or
   umax / umin for integers."
  (declare (ignore result-type))
  (destructuring-bind (x lo hi) arg-vals
    (let ((type-name (first arg-types)))
      (multiple-value-bind (cat bits lanes) (%hw-type-parts type-name)
        (if (eq cat :float)
            (%hw-intrinsic builder module "minnum" type-name
                           (%hw-intrinsic builder module "maxnum" type-name x lo) hi)
            (%hw-int-intrinsic builder module "min" cat bits lanes
                               (%hw-int-intrinsic builder module "max" cat bits lanes x lo) hi))))))

(defun %185-helper-call (builder module name ret-type arg-vals body-fn)
  "Call the internal helper NAME : RET-TYPE(types of ARG-VALS), creating it in MODULE on first use with a
   body built by BODY-FN, called as (BODY-FN helper-builder param-values) and returning the value to ret.
   SPIR_FUNC on SPIR-V; the call site gets the callee's CC.

   BUG 120 (2026-12-31): no longer noinline on ANY backend.  The BMG miscompiles that made the helper
   noinline do not reproduce on Intel driver 32.0.101.9261 (Arc B580), and the noinline made every shift /
   popcount an IGC stack call (the 234 radix sort ran 20-39% slower for it).  History:
   Endeavour 200 (BUG 138): the helper was noinline ON SPIR-V ONLY.  The noinline exists for the BMG,
   which failed zeModuleCreate when these bodies were inlined (BUG 120 family).  On PTX it bought nothing
   and cost a call per ash / popcount in the hottest loops -- and kept ptxas from fusing (logand (ash w -8)
   255u) into bfe.u32.  With internal linkage and no noinline, LLVM inlines the helper on PTX."
  (let* ((n (length arg-vals))
         (existing (crisp.llvm-bindings::llvm-get-named-function module name))
         (fnty (cffi:with-foreign-objects ((ptypes :pointer (max 1 n)))
                 (loop for i from 0 for v in arg-vals
                       do (setf (cffi:mem-aref ptypes :pointer i) (llvm-type-of v)))
                 (crisp.llvm-bindings::llvm-function-type ret-type ptypes n nil)))
         (fn (if (not (cffi:null-pointer-p existing))
                 existing
                 (let ((fn (crisp.llvm-bindings::llvm-add-function module name fnty))
                       (tmp (llvm-create-builder)))
                   (log:debug "%185-helper-call: creating ~a (inlinable, backend ~a)" name *target-backend*)
                   (crisp.llvm-bindings::llvm-set-linkage fn 8)            ; LLVMInternalLinkage
                   (when (eq *target-backend* :spirv)
                     (llvm-set-function-call-conv fn 75))                 ; SPIR_FUNC
                   (unwind-protect
                        (progn
                          (llvm-position-builder-at-end tmp (llvm-append-basic-block fn "entry"))
                          (llvm-build-ret tmp (funcall body-fn tmp
                                                       (loop for i below n
                                                             collect (crisp.llvm-bindings::llvm-get-param fn i)))))
                     (llvm-dispose-builder tmp))
                   fn)))
         (call (cffi:with-foreign-objects ((avals :pointer (max 1 n)))
                 (loop for i from 0 for v in arg-vals do (setf (cffi:mem-aref avals :pointer i) v))
                 (crisp.llvm-bindings::llvm-build-call2 builder fnty fn avals n "helper_call"))))
    (%propagate-callee-cc-to-call call fn)
    call))

(defmethod %hw-lower ((op (eql '%185-logand)) builder module arg-vals arg-types result-type)
  "logand (endeavour 185)."
  (declare (ignore module arg-types result-type))
  (crisp.llvm-bindings::llvm-build-and builder (first arg-vals) (second arg-vals) "logand"))

(defmethod %hw-lower ((op (eql '%185-logior)) builder module arg-vals arg-types result-type)
  "logior (endeavour 185)."
  (declare (ignore module arg-types result-type))
  (crisp.llvm-bindings::llvm-build-or builder (first arg-vals) (second arg-vals) "logior"))

(defmethod %hw-lower ((op (eql '%185-logxor)) builder module arg-vals arg-types result-type)
  "logxor (endeavour 185)."
  (declare (ignore module arg-types result-type))
  (crisp.llvm-bindings::llvm-build-xor builder (first arg-vals) (second arg-vals) "logxor"))

(defmethod %hw-lower ((op (eql '%185-lognot)) builder module arg-vals arg-types result-type)
  "lognot (endeavour 185)."
  (declare (ignore module arg-types result-type))
  (crisp.llvm-bindings::llvm-build-not builder (first arg-vals) "lognot"))

(defmethod %hw-lower ((op (eql '%185-popcount)) builder module arg-vals arg-types result-type)
  "popcount (endeavour 185): llvm.ctpop -- set bits of the two's-complement representation.
   Behind a noinline helper: inline, the BMG gave a wrong lane (BUG 120 family)."
  (declare (ignore result-type))
  (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
    (let ((ity (%hw-int-llvm-type bits lanes))
          (iname (format nil "llvm.ctpop.~a" (%hw-intrinsic-suffix cat bits lanes nil))))
      (%185-helper-call builder module (format nil "__crisp_popcount_~(~a~)" (first arg-types)) ity arg-vals
                        (lambda (b params) (%hw-call b module iname ity params "popcount"))))))

(defun %185-ash-body (builder module x c x-type)
  "ash (endeavour 185, D3) of X by C (already X-TYPE).  Branch-free:
     left  = count >= bits ? 0 : x << count
     right = x >> min(-count, bits-1)   (ashr: sign fill; lshr for unsigned, and 0 when -count >= bits)
     ash   = count >= 0 ? left : right"
  (multiple-value-bind (cat bits) (%hw-type-parts x-type)
    (let* ((unsigned-p (eq cat :unsigned-int))
           (ity (crisp-type-to-llvm-type x-type module))
           (zero (llvm-const-int ity 0 0))
           (width (llvm-const-int ity bits 0))
           (top (llvm-const-int ity (1- bits) 0)))
      (labels ((icmp (pred a b) (llvm-build-icmp builder pred a b "ash_c"))
               (sel (p a b) (crisp.llvm-bindings::llvm-build-select builder p a b "ash_sel"))
               (umin (a b) (sel (icmp +llvm-int-ult+ a b) a b)))
        (let* ((nonneg (icmp +llvm-int-sge+ c zero))
               (lc (umin (sel nonneg c zero) top))
               (left (sel (icmp +llvm-int-sge+ c width) zero
                          (crisp.llvm-bindings::llvm-build-shl builder x lc "ash_shl")))
               (n (llvm-build-sub builder zero c "ash_neg"))
               (rc (umin (sel nonneg zero n) top))
               (right (if unsigned-p
                          (sel (icmp +llvm-int-sge+ n width) zero
                               (crisp.llvm-bindings::llvm-build-l-shr builder x rc "ash_lshr"))
                          (crisp.llvm-bindings::llvm-build-a-shr builder x rc "ash_ashr"))))
          (sel nonneg left right))))))

(defmethod %hw-lower ((op (eql '%185-ash)) builder module arg-vals arg-types result-type)
  "ash (endeavour 185, D3): see %185-ash-body.  Behind a noinline helper: inline, the BMG failed
   zeModuleCreate (BUG 120 family)."
  (declare (ignore result-type))
  (let* ((x-type (first arg-types))
         (c (build-cast-if-needed builder module (second arg-vals) (second arg-types) x-type)))
    (%185-helper-call builder module (format nil "__crisp_ash_~(~a~)" x-type)
                      (crisp-type-to-llvm-type x-type module) (list (first arg-vals) c)
                      (lambda (b params) (%185-ash-body b module (first params) (second params) x-type)))))

(defun %185-ocl-builtin-name (base bits)
  "The Itanium-mangled OpenCL builtin BASE for a float (32) or double (64) argument: _Z4tanhf."
  (format nil "_Z~a~a~a" (length base) base (if (= bits 64) "d" "f")))

(defun %185-transcendental-call (builder module x type-name base)
  "Call transcendental BASE (\"tanh\" \"erf\" \"exp2\") of X through the target's callee."
  (multiple-value-bind (cat bits) (%hw-type-parts type-name)
    (declare (ignore cat))
    (let ((callee (cond
                    ((string= base "exp2")
                     (%math-call-name "llvm.exp2" "native_exp2" "__nv_exp2" nil 1 bits))
                    ((eq *target-backend* :ptx)
                     (%libdevice-fn-name (format nil "__nv_~a" base) (= bits 32)))
                    (t (%185-ocl-builtin-name base bits)))))
      (log:debug "%185-transcendental-call: ~a ~a -> ~a" base type-name callee)
      (%apply-precision-fmf
       (%hw-call builder module callee (crisp-type-to-llvm-type type-name module) (list x)
                 (format nil "~a_tmp" base))))))

(defmethod %hw-lower ((op (eql '%185-tanh)) builder module arg-vals arg-types result-type)
  "tanh (endeavour 185 P3)."
  (declare (ignore result-type))
  (%185-transcendental-call builder module (first arg-vals) (first arg-types) "tanh"))

(defmethod %hw-lower ((op (eql '%185-erf)) builder module arg-vals arg-types result-type)
  "erf (endeavour 185 P3)."
  (declare (ignore result-type))
  (%185-transcendental-call builder module (first arg-vals) (first arg-types) "erf"))

(defmethod %hw-lower ((op (eql '%185-exp2)) builder module arg-vals arg-types result-type)
  "exp2 (endeavour 185 P3)."
  (declare (ignore result-type))
  (%185-transcendental-call builder module (first arg-vals) (first arg-types) "exp2"))

(defmethod %hw-lower ((op (eql '%185-frem)) builder module arg-vals arg-types result-type)
  "Float rem (endeavour 185): LLVM frem, i.e. C fmod -- truncating, sign of the dividend."
  (declare (ignore module arg-types result-type))
  (%apply-precision-fmf (crisp.llvm-bindings::llvm-build-frem builder (first arg-vals) (second arg-vals) "frem")))

(defun %185-fmod-body (builder module x y type-name)
  "Float mod: r = frem(x, y); r + y when r /= 0 and r, y differ in sign."
  (let* ((zero (%hw-float-const builder module type-name 0.0))
         (r (crisp.llvm-bindings::llvm-build-frem builder x y "fmod_r"))
         (r-nonzero (llvm-build-fcmp builder 6 r zero "fmod_nz"))           ; ONE: ordered, not equal
         (signs-differ (crisp.llvm-bindings::llvm-build-xor
                        builder
                        (llvm-build-fcmp builder +llvm-real-olt+ r zero "fmod_rneg")
                        (llvm-build-fcmp builder +llvm-real-olt+ y zero "fmod_yneg") "fmod_x")))
    (crisp.llvm-bindings::llvm-build-select
     builder (crisp.llvm-bindings::llvm-build-and builder r-nonzero signs-differ "fmod_fix")
     (llvm-build-fadd builder r y "fmod_ry") r "fmod")))

(defmethod %hw-lower ((op (eql '%185-fmod)) builder module arg-vals arg-types result-type)
  "Float mod (endeavour 185): see %185-fmod-body.  Behind a noinline helper (BUG 120 family)."
  (declare (ignore result-type))
  (let ((type-name (first arg-types)))
    (%185-helper-call builder module (format nil "__crisp_fmod_~(~a~)" type-name)
                      (crisp-type-to-llvm-type type-name module) arg-vals
                      (lambda (b params) (%185-fmod-body b module (first params) (second params) type-name)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 211 -- shift / rotate lowering (funnel shifts; a noinline helper on SPIR-V)
;;;; See tests/spec/211-shift-rotate/shift-rotate.md.
;;;; ----------------------------------------------------------------------

(defun %211-shift-rotate-body (builder module kind x c x-type)
  "Endeavour 211: the body of a shift / rotate of X by C (already X-TYPE), KIND one of :shl :shr :rotl
   :rotr.  The count is taken modulo the width:
     shifts  -> (and c (bits - 1)) then shl / lshr (unsigned) / ashr (signed).  LLVM drops the and when it
                can prove c's range; on PTX the shift is then one instruction.
     rotates -> llvm.fshl / llvm.fshr (x, x, c), whose count is ALREADY modulo the width by definition;
                NVPTX makes a 32-bit one a single shf.l.wrap / shf.r.wrap."
  (multiple-value-bind (cat bits) (%hw-type-parts x-type)
    (let ((ity (crisp-type-to-llvm-type x-type module)))
      (log:debug "%211-shift-rotate-body: ~a ~a (~a bits, ~a)" kind x-type bits cat)
      (ecase kind
        ((:shl :shr)
         (let ((m (crisp.llvm-bindings::llvm-build-and builder c (llvm-const-int ity (1- bits) 0) "sh_cnt")))
           (cond ((eq kind :shl) (crisp.llvm-bindings::llvm-build-shl builder x m "shift_left"))
                 ((eq cat :unsigned-int) (crisp.llvm-bindings::llvm-build-l-shr builder x m "shift_right"))
                 (t (crisp.llvm-bindings::llvm-build-a-shr builder x m "shift_right")))))
        ((:rotl :rotr)
         (%hw-call builder module
                   (format nil "llvm.~a.~a" (if (eq kind :rotl) "fshl" "fshr") (%hw-intrinsic-suffix cat bits nil nil))
                   ity (list x x c) "rotate"))))))

(defun %211-lower (kind builder module arg-vals arg-types)
  "Endeavour 211: lower shift / rotate KIND through an internal helper __crisp_<kind>_<type> -- noinline
   on SPIR-V only (the BMG needs it for inline integer bodies, BUG 120 family), inlined on PTX
   (%185-helper-call).  The count is converted to the operand's type first, as for ash."
  (let* ((x-type (first arg-types))
         (c (build-cast-if-needed builder module (second arg-vals) (second arg-types) x-type))
         (helper (format nil "__crisp_~a_~(~a~)"
                         (ecase kind (:shl "shift_left") (:shr "shift_right") (:rotl "rotate_left") (:rotr "rotate_right"))
                         x-type)))
    (%185-helper-call builder module helper (crisp-type-to-llvm-type x-type module) (list (first arg-vals) c)
                      (lambda (b params)
                        (%211-shift-rotate-body b module kind (first params) (second params) x-type)))))

(defmethod %hw-lower ((op (eql '%211-shift-left)) builder module arg-vals arg-types result-type)
  "shift-left (endeavour 211): x << (n mod width)."
  (declare (ignore result-type))
  (%211-lower :shl builder module arg-vals arg-types))

(defmethod %hw-lower ((op (eql '%211-shift-right)) builder module arg-vals arg-types result-type)
  "shift-right (endeavour 211): x >> (n mod width); logical for unsigned, arithmetic for signed."
  (declare (ignore result-type))
  (%211-lower :shr builder module arg-vals arg-types))

(defmethod %hw-lower ((op (eql '%211-rotate-left)) builder module arg-vals arg-types result-type)
  "rotate-left (endeavour 211): llvm.fshl(x, x, n), n mod width."
  (declare (ignore result-type))
  (%211-lower :rotl builder module arg-vals arg-types))

(defmethod %hw-lower ((op (eql '%211-rotate-right)) builder module arg-vals arg-types result-type)
  "rotate-right (endeavour 211): llvm.fshr(x, x, n), n mod width."
  (declare (ignore result-type))
  (%211-lower :rotr builder module arg-vals arg-types))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 212 -- warp vote lowering (vote.sync on PTX, group-non-uniform ops on SPIR-V)
;;;; See tests/spec/212-warp-vote/warp-vote.md.
;;;; ----------------------------------------------------------------------

(defun %212-pred-i1 (builder pred)
  "Endeavour 212: the vote predicate PRED (an LLVM integer value) as an i1, under if's rule: nonzero is
   true.  An i1 passes through."
  (let ((ty (crisp.llvm-bindings::llvm-type-of pred)))
    (if (= (crisp.llvm-bindings::llvm-get-int-type-width ty) 1)
        pred
        (crisp.llvm-bindings::llvm-build-icmp builder crisp.llvm-bindings::+llvm-int-ne+ pred
                                              (crisp.llvm-bindings::llvm-const-int ty 0 nil) "vote_pred"))))

(defun %212-vote-lower (kind builder module pred)
  "Endeavour 212: one warp vote of KIND (:ballot :any :all) on predicate PRED, as ONE hardware op.
     PTX     llvm.nvvm.vote.{ballot,any,all}.sync with the full member mask -- legal because the analyzer
             only lets a vote run where every lane of the warp reaches it (as for the shuffles).
     SPIR-V  __spirv_GroupNonUniformBallot (Subgroup scope; component 0 of its uvec4 holds lanes 0..31)
             / __spirv_GroupNonUniformAny / __spirv_GroupNonUniformAll.
   :ballot returns an i32 mask; :any / :all return a 0 / 1 i32 (a Crisp condition, like a comparison)."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (i1 (crisp.llvm-bindings::llvm-int1-type))
         (p (%212-pred-i1 builder pred))
         (zext (lambda (v) (crisp.llvm-bindings::llvm-build-zext builder v i32 "vote_i32"))))
    (log:debug "%212-vote-lower: ~a backend=~a" kind *target-backend*)
    (if (eq *target-backend* :ptx)
        (let ((full (crisp.llvm-bindings::llvm-const-int i32 #xFFFFFFFF nil)))
          (ecase kind
            (:ballot (%coop-call builder module "llvm.nvvm.vote.ballot.sync" i32 (list i32 i1) (list full p)))
            (:any (funcall zext (%coop-call builder module "llvm.nvvm.vote.any.sync" i1 (list i32 i1) (list full p))))
            (:all (funcall zext (%coop-call builder module "llvm.nvvm.vote.all.sync" i1 (list i32 i1) (list full p))))))
        (let ((scope (crisp.llvm-bindings::llvm-const-int i32 3 nil)))   ; Subgroup
          (ecase kind
            (:ballot
             (let* ((v4 (crisp.llvm-bindings::llvm-vector-type i32 4))
                    (mask4 (%coop-call builder module "__spirv_GroupNonUniformBallot" v4 (list i32 i1) (list scope p))))
               (crisp.llvm-bindings::llvm-build-extract-element
                builder mask4 (crisp.llvm-bindings::llvm-const-int i32 0 nil) "ballot_lo")))
            (:any (funcall zext (%coop-call builder module "__spirv_GroupNonUniformAny" i1 (list i32 i1) (list scope p))))
            (:all (funcall zext (%coop-call builder module "__spirv_GroupNonUniformAll" i1 (list i32 i1) (list scope p)))))))))

(defmethod %hw-lower ((op (eql '%212-warp-ballot)) builder module arg-vals arg-types result-type)
  "warp-ballot (endeavour 212): uint mask, bit L set iff lane L's predicate is true."
  (declare (ignore arg-types result-type))
  (%212-vote-lower :ballot builder module (first arg-vals)))

(defmethod %hw-lower ((op (eql '%212-warp-any)) builder module arg-vals arg-types result-type)
  "warp-any? (endeavour 212): 1 when the predicate holds in some lane of the warp, else 0."
  (declare (ignore arg-types result-type))
  (%212-vote-lower :any builder module (first arg-vals)))

(defmethod %hw-lower ((op (eql '%212-warp-all)) builder module arg-vals arg-types result-type)
  "warp-all? (endeavour 212): 1 when the predicate holds in every lane of the warp, else 0."
  (declare (ignore arg-types result-type))
  (%212-vote-lower :all builder module (first arg-vals)))


;; -- comparisons --

;; Redefining to be more generic and careful about accessors
(defmacro def-comparison-codegen (type-name int-pred float-pred accessor-prefix)
  (let ((left-accessor (intern (format nil "~a-LEFT-ARG" accessor-prefix)))
        (right-accessor (intern (format nil "~a-RIGHT-ARG" accessor-prefix))))
    `(defmethod generate-node-ir ((node ,type-name) builder module var-env di-builder di-scope location-map)
       (multiple-value-bind (lhs lhs-loc) (generate-node-ir (,left-accessor node) builder module var-env di-builder di-scope location-map)
         (declare (ignore lhs-loc))
         (multiple-value-bind (rhs rhs-loc) (generate-node-ir (,right-accessor node) builder module var-env di-builder di-scope location-map)
           (declare (ignore rhs-loc))
           (let* ((lhs-type-name (get-single-value-type (,left-accessor node)))
                  (lhs-type (gethash lhs-type-name *crisp-types*))
                  ;; Ensure MVR structs are unpacked (comparing primary values)
                  (lhs (extract-primary-value builder lhs (semantic-node-type (,left-accessor node))))
                  (rhs (extract-primary-value builder rhs (semantic-node-type (,right-accessor node))))
                  ;; Determine predicate based on type. Note: Signed vs Unsigned integers might need different predicates!
                  ;; This is a simplification. Ideally semantic analysis distinguishes signed/unsigned ops
                  ;; or we check the type category here.
                  (is-unsigned (eq (crisp-type-category lhs-type) :unsigned-int))
                  (int-pred-val ,int-pred)
                  ;; Adjust for unsigned if needed (e.g., UGT vs SGT)
                  (final-int-pred (if is-unsigned
                                      (case int-pred-val
                                        (,+llvm-int-sgt+ ,+llvm-int-ugt+)
                                        (,+llvm-int-sge+ ,+llvm-int-uge+)
                                        (,+llvm-int-slt+ ,+llvm-int-ult+)
                                        (,+llvm-int-sle+ ,+llvm-int-ule+)
                                        (t int-pred-val))
                                      int-pred-val))

                  (cmp-inst
                   (cond
                    ((member (crisp-type-category lhs-type) '(:signed-int :unsigned-int))
                      (llvm-build-icmp builder final-int-pred lhs rhs "icmp_tmp"))
                    ((eq (crisp-type-category lhs-type) :float)
                      (llvm-build-fcmp builder ,float-pred lhs rhs "fcmp_tmp"))
                    (t (error "Unsupported comparison type: ~a" lhs-type-name)))))

             (let ((result (llvm-build-zext builder cmp-inst (llvm-int32-type) "bool_ext")))
               (values result nil))))))))

(def-comparison-codegen semantic-eq +llvm-int-eq+ +llvm-real-oeq+ "SEMANTIC-EQ")
(def-comparison-codegen semantic-neq +llvm-int-ne+ +llvm-real-one+ "SEMANTIC-NEQ")
(def-comparison-codegen semantic-lt +llvm-int-slt+ +llvm-real-olt+ "SEMANTIC-LT")
(def-comparison-codegen semantic-le +llvm-int-sle+ +llvm-real-ole+ "SEMANTIC-LE")
(def-comparison-codegen semantic-gt +llvm-int-sgt+ +llvm-real-ogt+ "SEMANTIC-GT")
(def-comparison-codegen semantic-ge +llvm-int-sge+ +llvm-real-oge+ "SEMANTIC-GE")

(defun prepare-call-arguments (builder module var-env di-builder di-scope location-map arg-nodes param-types param-count)
  "Prepares arguments for a function call by generating IR, exploding values, and filling a CFFI array."
  (let ((args-array (cffi:foreign-alloc 'llvm-value-ref :count param-count))
        (idx 0))
    (loop for arg-node in arg-nodes
          for param-type-spec in param-types ; param-types is already a list of type-specs
          do (multiple-value-bind (arg-val arg-loc) (generate-node-ir arg-node builder module var-env di-builder di-scope location-map)
               (declare (ignore arg-loc))
               (let* ((arg-type-spec (semantic-node-type arg-node))
                      (prim-val (extract-primary-value builder arg-val arg-type-spec))
                      (exploded-vals (explode-value builder prim-val param-type-spec)))
                 (dolist (val exploded-vals)
                   (setf (cffi:mem-aref args-array 'llvm-value-ref idx) val)
                   (incf idx)))))
    args-array))

(defmacro def-cast-codegen (node-type docstring arg-accessor type-accessor &body body)
  `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
     ,docstring
     (multiple-value-bind (raw-arg-val arg-loc)
         (generate-node-ir (,arg-accessor node) builder module var-env di-builder di-scope location-map)
       (declare (ignore arg-loc))
       (let* ((arg-node (,arg-accessor node))
              (arg-type (semantic-node-type arg-node))
              (arg-val (extract-primary-value builder raw-arg-val arg-type))
              (from-type-spec (get-single-value-type arg-node))
              (to-type-spec (,type-accessor node))
              (to-llvm-type (ignore-errors (crisp-type-to-llvm-type to-type-spec module))))
         (declare (ignorable from-type-spec to-type-spec to-llvm-type))
         (values (progn ,@body) nil)))))

(def-cast-codegen semantic-value-cast "Generates IR for a value-preserving cast."
  semantic-value-cast-arg semantic-value-cast-type
  (build-cast-if-needed builder module arg-val from-type-spec to-type-spec))

(def-cast-codegen semantic-bitcast "Generates IR for a bitcast."
  semantic-bitcast-arg semantic-bitcast-type
  (llvm-build-bit-cast builder arg-val to-llvm-type "bitcast"))

(def-cast-codegen semantic-fp-truncate-cast "Generates IR for a float-to-integer truncation cast."
  semantic-fp-truncate-cast-arg semantic-fp-truncate-cast-type
  (llvm-build-fp-to-si builder arg-val to-llvm-type "fptosi"))

(def-cast-codegen semantic-truncate "Generates IR for (truncate val) -> (values int rem)."
  semantic-truncate-arg semantic-truncate-type
  (let* ((quot-type (or *cached-int32-type* (llvm-int32-type)))
         (rem-type (llvm-float-type)) ;; Assuming float input for now
         (quot-val (llvm-build-fp-to-si builder arg-val quot-type "quot"))
         (quot-float (llvm-build-si-to-fp builder quot-val rem-type "quot_f"))
         (rem-val (llvm-build-fsub builder arg-val quot-float "rem"))
         (struct-type (get-llvm-return-type module to-type-spec))
         (agg-undef (llvm-get-undef struct-type))
         (agg-0 (llvm-build-insert-value builder agg-undef quot-val 0 "res_q")))
    (llvm-build-insert-value builder agg-0 rem-val 1 "res_r")))


;;;; Endeavour 193: die (exit/unwind + the die record), the runtime checks, and the log.

(defun %193-die-record-global (module)
  "Endeavour 193.  The module-scope die record: @__crisp_die_record, [4 x i32] in addrspace(1),
   zero-initialised, external (Export) linkage so the host can find it by name
   (zeModuleGetGlobalPointer / cuModuleGetGlobal).  Layout: site_id, group_id, local_id, reserved."
  (let ((g (llvm-get-named-global module "__crisp_die_record")))
    (if (and g (not (cffi:null-pointer-p g)))
        g
        (let* ((ty (llvm-array-type (llvm-int32-type) 4))
               (g (llvm-add-global-in-addrspace module ty "__crisp_die_record" 1)))
          (llvm-set-initializer g (llvm-const-null ty))
          (log:info "193: created @__crisp_die_record")
          g))))

(defun %193-build-bail-return (builder)
  "Endeavour 193.  Returns from the function BUILDER is in with zero of its return type (ret void
   for a void function or kernel).  The value is never used: every caller bails out after it."
  (let* ((fn (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (ret-ty (crisp.llvm-bindings::llvm-get-return-type (crisp.llvm-bindings::llvm-global-get-value-type fn))))
    (if (= (llvm-get-type-kind ret-ty) 0)     ; LLVMVoidTypeKind
        (llvm-build-ret-void builder)
        (llvm-build-ret builder (llvm-const-null ret-ty)))))

(defun %193-emit-die (builder module location &optional node var-env di-builder di-scope location-map info)
  "Endeavour 193.  The die lowering: claim the die record (CAS site id over 0, relaxed); the winner
   writes its linear group id and local id into words 1 and 2.  Then set this thread's die flag and
   return.  Code after it goes into a fresh block with no predecessors, as return-from-loop does.
   INFO, when given, is the site's (MESSAGE FILE LINE); otherwise analysis recorded it."
  (unless *die-flag-ptr*
    (error "Compiler bug (endeavour 193): die reached codegen in a function that was not marked may-die (location ~s)." location))
  (let* ((info (or info (gethash location *die-messages*)))
         ;; One id per source location: a two-target compile (spv + ptx) generates the module
         ;; twice, and a template body may be instantiated more than once.
         (existing (find location *die-sites* :key #'fifth :test #'equal))
         (site-id (if existing (first existing) (1+ (length *die-sites*))))
         (rec (%193-die-record-global module))
         (rec-ty (llvm-array-type (llvm-int32-type) 4))
         (i32 (llvm-int32-type))
         (fn (llvm-get-basic-block-parent (llvm-get-insert-block builder))))
    (unless existing
      (push (list site-id (second info) (third info) (first info) location) *die-sites*))
    (log:info "193: die site ~d: ~a:~a ~s" site-id (second info) (third info) (first info))
    (let* ((pair (crisp.llvm-bindings::llvm-build-atomic-cmpxchg
                  builder rec (llvm-const-int i32 0 0) (llvm-const-int i32 site-id 0) 2 2 0))
           (won (llvm-build-extract-value builder pair 1 "die_won"))
           (fill (llvm-append-basic-block fn "die_fill"))
           (done (llvm-append-basic-block fn "die_done")))
      (llvm-build-cond-br builder won fill done)
      (llvm-position-builder-at-end builder fill)
      (when node
        (loop for arg in (semantic-call-args node)
              for word from 1
              do (let* ((v (generate-node-ir arg builder module var-env di-builder di-scope location-map))
                        (idx (cffi:foreign-alloc 'llvm-value-ref :count 2)))
                   (setf (cffi:mem-aref idx 'llvm-value-ref 0) (llvm-const-int i32 0 0)
                         (cffi:mem-aref idx 'llvm-value-ref 1) (llvm-const-int i32 word 0))
                   (llvm-build-store builder v
                                     (llvm-build-in-bounds-gep2 builder rec-ty rec idx 2 "die_word")))))
      (llvm-build-br builder done)
      (llvm-position-builder-at-end builder done))
    (llvm-build-store builder (llvm-const-int i32 1 0) *die-flag-ptr*)
    (%193-build-bail-return builder)
    (llvm-position-builder-at-end builder (llvm-append-basic-block fn "after_die"))
    (values nil nil)))

(defun %193-check-id-nodes (location)
  "Endeavour 193.  The die record's id expressions for a check placed at CODEGEN: analysed on the
   spot (the builtin analyzers need no environment), as if in a dispatch context."
  (let ((*in-dispatch-context* t))
    (loop for f in +193-die-id-forms+
          for i from 1
          collect (analyze-expression f nil (or *compiler-context* (make-compiler-context))
                                      (append location (list :check i))))))

(defun %handle-die-intrinsic (builder module)
  "Endeavour 193.  A failed codegen-placed runtime check: die at the check's site
   (*193-check-site*, bound by the node being generated).  Was llvm.trap -- a silent no-op on L0."
  (let* ((site (or *193-check-site* (cons '(:unknown-check) "runtime check failed")))
         (location (car site))
         (file-line (gethash location *193-location-sites*))
         (info (list (cdr site) (car file-line) (cdr file-line)))
         (node (make-semantic-call :name 'die :type '(nil)
                                   :args (%193-check-id-nodes location)
                                   :signature (first (gethash 'die *function-table*))
                                   :source-location location)))
    (log:info "193: runtime check site at ~s: ~a (~a)" location (cdr site) file-line)
    (%193-emit-die builder module (list :check location) node (make-hash-table) nil nil nil info)))

(defmethod generate-node-ir :around ((node semantic-make-view) builder module var-env di-builder di-scope location-map)
  "Endeavour 193: names the site of make-view's --runtime-checks bounds check."
  (declare (ignore builder module var-env di-builder di-scope location-map))
  (let ((*193-check-site* (cons (semantic-make-view-source-location node)
                                "bounds check: the view does not fit its source")))
    (call-next-method)))

(defmethod generate-node-ir :around ((node semantic-struct-member-update) builder module var-env di-builder di-scope location-map)
  "Endeavour 193: names the site of a storage handle update's --runtime-checks bounds check."
  (declare (ignore builder module var-env di-builder di-scope location-map))
  (let ((*193-check-site* (cons (semantic-struct-member-update-source-location node)
                                "bounds check: storage handle offset or length out of range")))
    (call-next-method)))

(defun %193-append-flag-param (fn-type)
  "Endeavour 193.  FN-TYPE with one more parameter at the end: the die flag pointer (ptr, addrspace 0
   -- the thread's private memory on both backends)."
  (let* ((n (llvm-count-param-types fn-type))
         (arr (cffi:foreign-alloc 'llvm-type-ref :count (1+ n))))
    (when (plusp n)
      (llvm-get-param-types fn-type arr))
    (setf (cffi:mem-aref arr 'llvm-type-ref n) (llvm-pointer-type (llvm-int32-type) 0))
    (llvm-function-type (crisp.llvm-bindings::llvm-get-return-type fn-type) arr (1+ n) nil)))

(defun %193-call-flag-arg (callee caller-fn)
  "Endeavour 193.  The die flag a call to may-die CALLEE passes.  The caller must itself be
   may-die (propagation guarantees it); if not, the call graph was incomplete -- fail loudly."
  (or *die-flag-ptr*
      (error "Compiler bug (endeavour 193): ~a calls may-die function ~a but has no die flag.  (A die that only a macro produces, in a callee defined AFTER its caller, is not seen by Pass 1.)"
             (crisp.llvm-bindings::llvm-get-value-name caller-fn) callee)))

(defun %193-call-passes-flag-p (callee-sym callee-name module param-count)
  "Endeavour 193.  Does this call pass the die flag?  The callee must be may-die and not foreign,
   and if it is already in the module its LLVM signature must have the extra parameter -- a
   function created some other way never gets a mismatched call."
  (and (%193-may-die-p callee-sym)
       (not (gethash callee-sym *foreign-functions*))
       (let ((f (llvm-get-named-function module callee-name)))
         (or (cffi:null-pointer-p f)
             (= (llvm-count-params f) (1+ param-count))))))

(defun %193-log-global (module)
  "Endeavour 193.  @__crisp_log: [4 + C x i32] in addrspace(1), align 16, zero-initialised, Export
   linkage (the host reads it by name).  Words 0-1 are the 64-bit cursor."
  (let ((g (llvm-get-named-global module "__crisp_log")))
    (if (and g (not (cffi:null-pointer-p g)))
        g
        (let* ((ty (llvm-array-type (llvm-int32-type) (+ 4 (%193-log-capacity-words))))
               (g (llvm-add-global-in-addrspace module ty "__crisp_log" 1)))
          (llvm-set-initializer g (llvm-const-null ty))
          (crisp.llvm-bindings::llvm-set-alignment g 16)
          (log:info "193: created @__crisp_log (~d data words)" (%193-log-capacity-words))
          g))))

(defun %193-log-slot (builder value kind)
  "Endeavour 193.  VALUE (of decoding KIND) as an i64 log slot: integers sign- or zero-extended,
   floats by their bits."
  (let* ((i64 (llvm-int64-type))
         (ty (llvm-type-of value))
         (int-p (= (llvm-get-type-kind ty) 8)))          ; LLVMIntegerTypeKind
    (ecase kind
      ((:int :uint :long :ulong)
       (unless int-p
         (error "Compiler bug (endeavour 193): a ~a log value is not an LLVM integer" kind))
       (if (= (crisp.llvm-bindings::llvm-get-int-type-width ty) 64)
           value
           (if (eq kind :int)
               (llvm-build-sext builder value i64 "log_sext")
               (llvm-build-zext builder value i64 "log_zext"))))
      (:float
       (llvm-build-zext builder
                        (crisp.llvm-bindings::llvm-build-bit-cast builder value (llvm-int32-type) "log_fbits")
                        i64 "log_fslot"))
      (:double
       (crisp.llvm-bindings::llvm-build-bit-cast builder value i64 "log_dbits")))))

(defun %193-emit-log-message (node builder module var-env di-builder di-scope location-map)
  "Endeavour 193.  Writes one log message: claim 3 + 2N words with an atomic add on the cursor
   (relaxed; the cursor keeps counting past the end), and write the packet only if it fits."
  (let* ((location (semantic-call-source-location node))
         (info (gethash location *193-log-messages*))
         (pieces (first info))
         (kinds (remove-if #'stringp pieces))
         (existing (find location *log-sites* :key #'fifth :test #'equal))
         (site-id (if existing (first existing) (1+ (length *log-sites*))))
         (cap (%193-log-capacity-words))
         (nwords (+ 3 (* 2 (length kinds))))
         (i32 (llvm-int32-type))
         (i64 (llvm-int64-type))
         (log-ty (llvm-array-type i32 (+ 4 cap)))
         (g (%193-log-global module))
         (fn (llvm-get-basic-block-parent (llvm-get-insert-block builder))))
    (unless existing
      (push (list site-id (second info) (third info) pieces location) *log-sites*))
    (log:info "193: log site ~d: ~a:~a ~s" site-id (second info) (third info) pieces)
    ;; values first (in the current block), then claim, then write
    (let* ((args (semantic-call-args node))
           (gid (generate-node-ir (first args) builder module var-env di-builder di-scope location-map))
           (lid (generate-node-ir (second args) builder module var-env di-builder di-scope location-map))
           (slots (loop for arg in (cddr args)
                        for kind in kinds
                        collect (let ((v (generate-node-ir arg builder module var-env di-builder di-scope location-map)))
                                  (%193-log-slot builder (extract-primary-value builder v (semantic-node-type arg)) kind))))
           (off (crisp.llvm-bindings::llvm-build-atomic-rmw builder 1 g (llvm-const-int i64 nwords 0) 2 0)) ; add, monotonic
           (end (llvm-build-add builder off (llvm-const-int i64 nwords 0) "log_end"))
           (fits (llvm-build-icmp builder +llvm-int-ule+ end (llvm-const-int i64 cap 0) "log_fits"))
           (write (llvm-append-basic-block fn "log_write"))
           (done (llvm-append-basic-block fn "log_done")))
      (llvm-build-cond-br builder fits write done)
      (llvm-position-builder-at-end builder write)
      (let ((words (append (list (llvm-const-int i32 site-id 0) gid lid)
                           (loop for s in slots
                                 append (list (llvm-build-trunc builder s i32 "log_lo")
                                              (llvm-build-trunc builder
                                                                (crisp.llvm-bindings::llvm-build-l-shr builder s (llvm-const-int i64 32 0) "log_hi64")
                                                                i32 "log_hi"))))))
        (loop for w in words
              for k from 0
              do (let ((idx (cffi:foreign-alloc 'llvm-value-ref :count 2)))
                   (setf (cffi:mem-aref idx 'llvm-value-ref 0) (llvm-const-int i64 0 0)
                         (cffi:mem-aref idx 'llvm-value-ref 1)
                         (llvm-build-add builder off (llvm-const-int i64 (+ 4 k) 0) "log_idx"))
                   (llvm-build-store builder w (llvm-build-in-bounds-gep2 builder log-ty g idx 2 "log_word")))))
      (llvm-build-br builder done)
      (llvm-position-builder-at-end builder done))
    (values nil nil)))

(defun %193-module-can-die-p ()
  "Endeavour 193.  T when anything in the module may reach a die."
  (or *runtime-checks-enabled* (plusp (hash-table-count *may-die-functions*))))

(defun %193-load-die-site-relaxed (builder module)
  "Endeavour 193.  A relaxed atomic load of the die record's site word (non-zero once anyone died)."
  (let ((ld (llvm-build-load2 builder (llvm-int32-type) (%193-die-record-global module) "die_site_seen")))
    (llvm-set-ordering ld 2)                       ; monotonic
    (crisp.llvm-bindings::llvm-set-alignment ld 4)
    ld))

(defun %build-llvm-function-type (module return-type-names param-types)
  "Helper: Constructs an llvm-function-type and parameter count from a list of return types and parameter types."
  (let* ((llvm-return-type (get-llvm-return-type module return-type-names))
         (expanded-param-types (mapcan (lambda (p) (get-expanded-types p module)) param-types))
         (param-count (length expanded-param-types))
         (param-types-array (cffi:foreign-alloc 'llvm-type-ref :count param-count)))
    (loop for i from 0
          for type in expanded-param-types
          do (setf (cffi:mem-aref param-types-array 'llvm-type-ref i) type))
    (values (llvm-function-type llvm-return-type param-types-array param-count nil)
            param-count)))



(defun %propagate-callee-cc-to-call (call-inst callee-fn-val)
  "If CALLEE-FN-VAL is a function value, copy its calling convention to
   CALL-INST.  Safe to call even when callee is an arbitrary SSA value
   (e.g. a function pointer through generate-node-ir) — we only set CC
   when we have a concrete LLVM value in hand."
  (when (and call-inst callee-fn-val
             (not (cffi:null-pointer-p call-inst))
             (not (cffi:null-pointer-p callee-fn-val)))
    (let ((cc (crisp.llvm-bindings::llvm-get-function-call-conv callee-fn-val)))
      (crisp.llvm-bindings::llvm-set-instruction-call-conv call-inst cc))))

(defun %build-function-call (builder module var-env di-builder di-scope location-map node sig callee-name llvm-fn-type param-nodes param-count return-type-names)
  "Helper: Builds the actual function call instruction.

   Overlay change: propagate the callee's calling convention onto the
   resulting call instruction.  Required on SPV builds — see overlay
   header for the InstCombine UB bug this fix addresses.
   Endeavour 193: a call to a may-die function passes the die flag as a trailing argument, then
   loads it and returns from the caller if the callee died."
  (declare (ignore sig))
  (let* ((callee-sym (semantic-call-name node))
         (dies-p (%193-call-passes-flag-p callee-sym callee-name module param-count))
         (fn-type (if dies-p (%193-append-flag-param llvm-fn-type) llvm-fn-type))
         (arg-nodes (semantic-call-args node))
         (args-array (prepare-call-arguments builder module var-env di-builder di-scope location-map
                                             arg-nodes param-nodes param-count))
         (caller-fn (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (n-args (if dies-p (1+ param-count) param-count))
         (final-args (if dies-p
                         (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count n-args)))
                           (dotimes (i param-count)
                             (setf (cffi:mem-aref arr 'llvm-value-ref i) (cffi:mem-aref args-array 'llvm-value-ref i)))
                           (setf (cffi:mem-aref arr 'llvm-value-ref param-count) (%193-call-flag-arg callee-sym caller-fn))
                           arr)
                         args-array))
         (callee-fn (let ((f (llvm-get-named-function module callee-name)))
                      (if (cffi:null-pointer-p f)
                          (llvm-add-function module callee-name fn-type)
                          f)))
         (call-inst (llvm-build-call2 builder
                                      fn-type
                                      callee-fn
                                      final-args
                                      n-args
                                      (if (or (null return-type-names)
                                              (equal return-type-names '(nil))
                                              (and (consp return-type-names) (eq (first return-type-names) 'void)))
                                          ""
                                          "call_tmp")))
         (di-location (%attach-debug-loc call-inst node module di-builder di-scope location-map)))
    (%propagate-callee-cc-to-call call-inst callee-fn)
    (when dies-p
      (log:debug "193: call to may-die ~a -- checking the die flag after it" callee-name)
      (let* ((flag (llvm-build-load2 builder (llvm-int32-type) *die-flag-ptr* "die_flag_val"))
             (dead (llvm-build-icmp builder +llvm-int-ne+ flag (llvm-const-int (llvm-int32-type) 0 0) "died"))
             (bail (llvm-append-basic-block caller-fn "die_bail"))
             (cont (llvm-append-basic-block caller-fn "die_cont")))
        (llvm-build-cond-br builder dead bail cont)
        (llvm-position-builder-at-end builder bail)
        (%193-build-bail-return builder)
        (llvm-position-builder-at-end builder cont)))
    (values call-inst di-location)))



(defmethod generate-node-ir ((node semantic-call) builder module var-env di-builder di-scope location-map)
  "Generates IR for a function call.

   Endeavor 122 (FFI): a call to a function registered in *foreign-functions*
   uses its verbatim C name (no Crisp type-mangling), and its external
   declaration is given the target's device calling convention (SPIR_FUNC=75 on
   SPV; default on PTX) so the call instruction (which copies the callee's CC)
   matches the definition merged in from the linked .bc."
  ;; Endeavour 193: die (exit/unwind + the die record) and the log message.
  (when (eq (semantic-call-name node) 'die)
        (return-from generate-node-ir
          (%193-emit-die builder module (semantic-call-source-location node)
                         node var-env di-builder di-scope location-map)))
  (when (eq (semantic-call-name node) '%193-log-message)
        (return-from generate-node-ir
          (%193-emit-log-message node builder module var-env di-builder di-scope location-map)))

  (let* ((sig (semantic-call-signature node))
         (return-type-names (function-signature-return-types sig))
         (param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))

    (multiple-value-bind (llvm-fn-type param-count)
        (%build-llvm-function-type module return-type-names param-types)

      (let* ((foreign-c-name (gethash (semantic-call-name node) *foreign-functions*))
             (callee-name
              (if foreign-c-name
                  foreign-c-name
                  (let ((mangled-name (format nil "~a~{_~a~}" (semantic-call-name node)
                                        (mapcar #'mangle-type-spec param-types))))
                    (%171-llvm-symbol-name mangled-name)))))

        ;; Foreign: pre-declare with the device calling convention so the call's
        ;; propagated CC matches the linked definition.
        (when foreign-c-name
          (let ((f (llvm-get-named-function module callee-name)))
            (when (cffi:null-pointer-p f)
              (setf f (llvm-add-function module callee-name llvm-fn-type)))
            (when (eq *target-backend* :spirv)
              (llvm-set-function-call-conv f 75))))

        (%build-function-call builder module var-env di-builder di-scope location-map node sig
                              callee-name llvm-fn-type param-types param-count return-type-names)))))



(defmethod generate-node-ir ((node semantic-progn) builder module var-env di-builder di-scope location-map)
  "Generates IR for a progn expression."
  (let ((last-val nil))
    (dolist (sub-node (semantic-progn-body node))
      (setf last-val (generate-node-ir sub-node builder module var-env di-builder di-scope location-map)))
    (values last-val nil)))

(defmethod generate-node-ir ((node semantic-with-precision) builder module var-env di-builder di-scope location-map)
  "Endeavor 126 (pass 5): per-region precision. Dynamically bind *math-precision* to
   the region's mode for the body's codegen — so the FMF stamped on the body's FP ops
   (via %apply-precision-fmf) reflects the region — UNLESS --force-math-precision is
   active (force locks precision; the region is ignored). Returns the last body
   form's value (like progn)."
  (let ((*math-precision* (if *force-math-precision*
                              *math-precision*
                              (semantic-with-precision-mode node))))
    (let ((last-val nil))
      (dolist (sub-node (semantic-with-precision-body node))
        (setf last-val (generate-node-ir sub-node builder module var-env di-builder di-scope location-map)))
      (values last-val nil))))


(defun %generate-let-binding (binding builder module let-env di-builder di-scope location-map memoized-aggregates)
  "Helper: Generates IR for a single let binding.
   Updates let-env with the new binding and returns the alloca.
   Extended to use llvm-build-extract-element for device-vector aggregates
   instead of llvm-build-extract-value (which is for struct aggregates only)."
  (let* ((var-name (car binding))
         (val-node (cdr binding))
         (llvm-type-name (get-single-value-type val-node)))

    (let ((val-ir
           (if (typep val-node 'semantic-extract-value)
               ;; If it's an extract, check if we've already generated the aggregate.
               (let* ((agg-node  (semantic-extract-value-aggregate-node val-node))
                      (agg-type  (semantic-node-type agg-node))
                      (ct        (%dvec-type-lookup agg-type))
                      (is-dvec   (and ct (eq (crisp-type-category ct) :device-vector)))
                      (agg-val   (or (gethash agg-node memoized-aggregates)
                                     ;; If not, generate and memoize it.
                                     (let ((new-agg-val (generate-expression-ir builder module let-env di-builder di-scope location-map agg-node)))
                                       (setf (gethash agg-node memoized-aggregates) new-agg-val)
                                       new-agg-val)))
                      (index     (semantic-extract-value-index val-node)))
                 (if is-dvec
                     ;; Device-vector: use extractelement (takes i32 index value)
                     (llvm-build-extract-element builder agg-val
                                                 (llvm-const-int (llvm-int32-type) index nil)
                                                 (format nil "comp_~d" index))
                     ;; Struct aggregate: use extractvalue (existing behaviour)
                     (llvm-build-extract-value builder agg-val index (format nil "extract_~a" index))))
               ;; Otherwise, it's a simple binding.
               ;; SENSITIVE CONTEXT UPDATE: We must set *compiler-context* binding name
               ;; so that make-scratch-cell can reconstruct the unique ID (sc_from_Fn_N).
               (let ((old-binding (compiler-context-current-binding-name *compiler-context*)))
                 (setf (compiler-context-current-binding-name *compiler-context*) var-name)
                 (unwind-protect
                     (generate-expression-ir builder module let-env di-builder di-scope location-map val-node)
                   (setf (compiler-context-current-binding-name *compiler-context*) old-binding))))))

      ;; Allocate and store
      (let ((alloca (llvm-build-alloca builder (crisp-type-to-llvm-type llvm-type-name module) (string-downcase var-name))))
        (llvm-build-store builder val-ir alloca)
        (setf (gethash var-name let-env) alloca)
        alloca))))

(defmethod generate-node-ir ((node semantic-let) builder module var-env di-builder di-scope location-map)
  "Generates IR for a let expression."
  ;; Create a new environment for the let block that inherits from the outer one.
  (let ((let-env (alexandria:copy-hash-table var-env))
        (memoized-aggregates (make-hash-table :test 'eq))
        ;; Endeavour 186 (BUG 125): rebound so a view's read-only-ness is scoped to this let.
        (*kernel-readonly-tensor-syms* *kernel-readonly-tensor-syms*))

    ;; Generate code for each binding
    (dolist (binding (semantic-let-bindings node))
      (%generate-let-binding binding builder module let-env di-builder di-scope location-map memoized-aggregates)
      (setf *kernel-readonly-tensor-syms*
            (%readonly-syms-after-binding *kernel-readonly-tensor-syms* binding)))

    ;; Generate code for the body, using the extended environment.
    ;; The result of the let is the result of the last expression in the body.
    (let ((last-val nil)
          (last-loc nil))
      (dolist (body-node (semantic-let-body node))
        (multiple-value-bind (val loc) (generate-expression-ir builder module let-env di-builder di-scope location-map body-node)
          (setf last-val val)
          (setf last-loc loc)))
      (values last-val last-loc))))




(defmethod generate-node-ir ((node semantic-funcall) builder module var-env di-builder di-scope location-map)
  "Generates IR for a funcall — function-pointer/function-literal style.

   Overlay change: propagate the callee's calling convention onto the
   resulting call instruction.  Same rationale as %build-function-call."
  (let* ((func-node (semantic-funcall-func-node node))
         (func-type-spec (semantic-node-type func-node))
         (return-type-names (semantic-funcall-type node))
         (has-return-value (not (null (remove 'nil return-type-names))))
         (param-types (cond
                       ((and (listp func-type-spec) (eq (first func-type-spec) :function-type))
                        (getf (cddr func-type-spec) :params))
                       ((and (listp func-type-spec) (eq (first func-type-spec) :function-literal))
                        (mapcar #'semantic-node-type (semantic-funcall-args node)))
                       (t (error "Codegen error: Invalid function type for funcall: ~a" func-type-spec)))))
    (multiple-value-bind (llvm-fn-type param-count)
        (%build-llvm-function-type module return-type-names param-types)
      (let* ((callee (generate-node-ir func-node builder module var-env di-builder di-scope location-map))
             (arg-nodes (semantic-funcall-args node))
             (args-array (prepare-call-arguments builder module var-env di-builder di-scope location-map
                                                 arg-nodes param-types param-count)))
        (let* ((call-inst (llvm-build-call2 builder
                                            llvm-fn-type
                                            callee
                                            args-array
                                            param-count
                                            (if has-return-value "funcall_tmp" "")))
               (di-location (%attach-debug-loc call-inst node module di-builder di-scope location-map)))
          (%propagate-callee-cc-to-call call-inst callee)
          (values call-inst di-location))))))


(defun terminator-p (block)
  "Checks if a basic block already has a terminator instruction."
  (not (cffi:null-pointer-p (llvm-get-basic-block-terminator block))))

(defun %if-result-llvm-type (type-spec module)
  "BUG 093.  The LLVM type of an IF's result slot.  An IF whose branches each return MULTIPLE values
   carries a multi-value type LIST, e.g. (float ulong); crisp-type-to-llvm-type reads that as a
   single spec and returns only the first type (`float`), so the slot, the merge load and the
   function's `ret` disagreed with the { float, i64 } the branches built, and llvm-as rejected the
   module.  A multi-value list gets the aggregate the multi-value `return` itself uses
   (get-llvm-return-type); every other spec -- a symbol, (int), (tensor ...), (cell ...) -- goes
   through crisp-type-to-llvm-type exactly as before.

   How a multi-value list is told apart from a compound spec (measured): valid-type-p is T for int,
   (int), (tensor ...), (vector ...), (cell ...) and NIL for (float ulong), (int int).  So: a list
   of length > 1 that is NOT itself a valid type, but whose elements all are."
  (if (and (consp type-spec)
           (> (length type-spec) 1)
           (not (valid-type-p type-spec))
           (every #'valid-type-p type-spec))
      (progn
        (log:debug "BUG 093: multi-value IF result ~s -> aggregate" type-spec)
        (get-llvm-return-type module type-spec))
      (crisp-type-to-llvm-type type-spec module)))

(defmethod generate-node-ir ((node semantic-if) builder module var-env di-builder di-scope location-map)
  "Generates IR for an if expression."
  ;; 1. Evaluate the condition
  (multiple-value-bind (cond-val cond-loc)
      (generate-node-ir (semantic-if-condition-node node) builder module var-env di-builder di-scope location-map)
    (declare (ignore cond-loc))
    ;; Condition must be i1 (boolean) for cond_br.
    ;; Our language uses i32, so we truncate.
    ;; Note: In strict LLVM, 0 is false, non-zero is usually true. Truncating blindly might lose info
    ;; if the value is like 2 (binary 10), trunc to i1 is 0 (false)!
    ;; Correct logic: icmp ne %val, 0
    (let ((cond-bool (llvm-build-icmp builder +llvm-int-ne+ cond-val (llvm-const-int (llvm-int32-type) 0 nil) "ifcond")))

      (let ((then-block (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "then"))
            (else-block (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "else"))
            (merge-block (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "ifcont"))

            ;; Determine result type and allocate scratch space if needed (alloca trick)
            (result-type-spec (semantic-node-type node)))

        ;; Note: The result type might be 'void (nil).
        (let ((result-alloca
               (unless (or (null result-type-spec)
                           (eq result-type-spec :void)
                           (eq result-type-spec 'void)
                           (equal result-type-spec '(nil)))
                 (let ((type (%if-result-llvm-type result-type-spec module)))
                   (llvm-build-alloca builder type "if_result")))))

          ;; --- Create Conditional Branch ---
          (llvm-build-cond-br builder cond-bool then-block else-block)

          ;; --- Then Block ---
          (llvm-position-builder-at-end builder then-block)
          (if (semantic-if-then-node node)
              (multiple-value-bind (then-val then-loc)
                  (generate-node-ir (semantic-if-then-node node) builder module var-env di-builder di-scope location-map)
                (declare (ignore then-loc))
                ;; A branch may legitimately produce no value (a `nil` literal, as in
                ;; the then-arm of (unless+ cond body) => (if+ cond nil body)). Then
                ;; then-val is NIL; skip the store so this path leaves the result
                ;; alloca undef (the branch is untaken under the uniform condition,
                ;; so the value is never observed) — same as a missing then-clause.
                (when (and result-alloca then-val)
                      (llvm-build-store builder then-val result-alloca)))
              ;; No then clause (e.g. unless). Treat as void/nil.
              nil)

          (unless (terminator-p (llvm-get-insert-block builder))
            (llvm-build-br builder merge-block))

          ;; --- Else Block ---
          (llvm-position-builder-at-end builder else-block)
          (if (semantic-if-else-node node)
              (multiple-value-bind (else-val else-loc)
                  (generate-node-ir (semantic-if-else-node node) builder module var-env di-builder di-scope location-map)
                (declare (ignore else-loc))
                ;; As with the then-arm: a `nil` else-value (e.g. (when+ cond body) or
                ;; a plain (if cond x nil)) yields NIL — skip the store, leaving undef
                ;; on the untaken path rather than crashing on a NIL store operand.
                (when (and result-alloca else-val)
                      (llvm-build-store builder else-val result-alloca)))
              ;; No else clause. If result expected, this is undefined behavior or nil.
              nil)
          (unless (terminator-p (llvm-get-insert-block builder))
            (llvm-build-br builder merge-block))

          ;; --- Merge Block ---
          (llvm-position-builder-at-end builder merge-block)
          (if result-alloca
              (let* ((type (%if-result-llvm-type result-type-spec module))
                     (result-val (llvm-build-load2 builder type result-alloca "if_res")))
                (values result-val nil))
              (values nil nil)))))))

(defmethod generate-node-ir ((node semantic-struct-construction) builder module var-env di-builder di-scope location-map)
  ;; ADV-018: the node's type may be c-t-qualified, (NAME :k v ...); the LLVM layout is NAME's.
  (let* ((type-name (%member-access-struct-name (semantic-struct-construction-type node)))
         (struct-def (lookup-struct-definition type-name))
         (llvm-type (ensure-struct-llvm-type type-name))
         (agg-val (llvm-get-undef llvm-type))
         (args (semantic-struct-construction-args node))
         (original-members (crisp-struct-definition-members struct-def))
         (field-indices (crisp-struct-definition-field-indices struct-def)))

    (log:info "Struct Construction: ~a" type-name)
    (log:info "  LLVM Type: ~a" (llvm-print-type-to-string llvm-type))
    (log:info "  Agg Val Type: ~a" (llvm-print-type-to-string (llvm-type-of agg-val)))

    (loop for arg in args
          for member in original-members
          for i from 0
          for field-name = (first member)
          for field-idx = (gethash field-name field-indices)
          do (let ((val (generate-node-ir arg builder module var-env di-builder di-scope location-map)))
               (setf agg-val (llvm-build-insert-value builder agg-val val field-idx (format nil "insert_~a" field-name)))))

    ;; Phase 5: If the logical type is a Handle (ptr) (e.g. Cell), but we constructed an Aggregate,
    ;; we must return the Handle (pointer to the aggregate).
    (let ((logical-type (resolve-type-to-llvm type-name)))
      (if (and (llvm-type-kind-is-pointer? logical-type)
               (not (llvm-type-kind-is-pointer? llvm-type)))
          (let ((handle (llvm-build-alloca builder llvm-type "cell_handle")))
            (llvm-build-store builder agg-val handle)
            (values handle nil))
          (values agg-val nil)))))

(defmethod generate-node-ir ((node semantic-ct-array) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for constructing a (array T N) value from N scalar T values.
   Emits a chain of insertvalue operations into an undef array of the appropriate LLVM type."
  (let* ((array-type (semantic-ct-array-type node))
         (val-nodes  (semantic-ct-array-val-nodes node))
         (llvm-type  (crisp-type-to-llvm-type array-type module))
         (result     (llvm-get-undef llvm-type)))
    (log:debug "CT-ARRAY codegen: type=~s, N=~a, llvm-type=~a" array-type (length val-nodes) (llvm-print-type-to-string llvm-type))
    (loop for vn in val-nodes
          for i from 0
          do (let ((val (generate-node-ir vn builder module var-env di-builder di-scope location-map)))
               (setf result (llvm-build-insert-value builder result val i
                                                     (format nil "arr_ins_~d" i)))))
    (values result nil)))



(defmethod generate-node-ir ((node semantic-extract-value) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for extracting a value from an aggregate.
   Device-vector aggregates use LLVMBuildExtractElement; struct aggregates
   use LLVMBuildExtractValue (existing behaviour)."
  (let* ((agg-node  (semantic-extract-value-aggregate-node node))
         (index     (semantic-extract-value-index node))
         (agg-type  (semantic-node-type agg-node))
         (ct        (%dvec-type-lookup agg-type))
         (is-dvec   (and ct (eq (crisp-type-category ct) :device-vector)))
         (agg-val   (generate-node-ir agg-node builder module var-env
                                      di-builder di-scope location-map)))

    (if is-dvec
        ;; Device-vector path: extractelement
        (let ((i32-idx (llvm-const-int (llvm-int32-type) index nil)))
          (log:debug "extract-element ~a[~a] (dvec ~a)" agg-type index agg-val)
          (values (llvm-build-extract-element
                   builder agg-val i32-idx (format nil "comp_~d" index))
                  nil))

        ;; Struct aggregate path (original logic)
        (let ((final-agg-val
               (if (llvm-type-kind-is-pointer? (llvm-type-of agg-val))
                   (let* ((crisp-type  agg-type)
                          (struct-type (if (and (listp crisp-type)
                                                (eq (first crisp-type) 'cell))
                                           (ensure-struct-llvm-type
                                            (mangle-template-struct-name
                                             'cell (rest crisp-type)))
                                           (if (symbolp crisp-type)
                                               (ensure-struct-llvm-type crisp-type)
                                               (error "Cannot extract from non-struct/handle type: ~a"
                                                      crisp-type)))))
                     (llvm-build-load2 builder struct-type agg-val "loaded_agg"))
                   agg-val)))
          (values (llvm-build-extract-value builder final-agg-val index
                                            (format nil "extract_~d" index))
                  nil)))))

(defmethod generate-node-ir ((node semantic-insert-value) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for inserting a value into an aggregate.
   Device-vector aggregates use LLVMBuildInsertElement; struct aggregates
   use LLVMBuildInsertValue (existing behaviour)."
  (let* ((agg-node   (semantic-insert-value-aggregate-node node))
         (index      (semantic-insert-value-index node))
         (value-node (semantic-insert-value-value-node node))
         (agg-type   (semantic-node-type agg-node))
         (ct         (%dvec-type-lookup agg-type))
         (is-dvec    (and ct (eq (crisp-type-category ct) :device-vector)))
         (agg-val    (generate-node-ir agg-node builder module var-env
                                       di-builder di-scope location-map))
         (value-val  (generate-node-ir value-node builder module var-env
                                       di-builder di-scope location-map)))

    (if is-dvec
        ;; Device-vector path: insertelement
        (let* ((final-val (extract-primary-value builder value-val
                                                 (semantic-node-type value-node)))
               (i32-idx  (llvm-const-int (llvm-int32-type) index nil)))
          (log:debug "insert-element ~a[~a] (dvec)" agg-type index)
          (values (llvm-build-insert-element builder agg-val final-val i32-idx
                                             (format nil "vec_ins_~d" index))
                  nil))

        ;; Struct aggregate path (original logic)
        (let ((final-agg-val
               (if (llvm-type-kind-is-pointer? (llvm-type-of agg-val))
                   (let* ((struct-type (if (symbolp agg-type)
                                          (ensure-struct-llvm-type agg-type)
                                          (error "Cannot insert into non-struct type: ~a"
                                                 agg-type))))
                     (llvm-build-load2 builder struct-type agg-val "loaded_agg"))
                   agg-val)))
          (let ((final-value-val (extract-primary-value builder value-val
                                                        (semantic-node-type value-node))))
            (values (llvm-build-insert-value builder final-agg-val final-value-val index
                                             (format nil "insert_~d" index))
                    nil))))))

(defmethod generate-node-ir ((node semantic-set!) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for (set! target value).
   Case 1: simple variable store.
   Case 2: cell/pointer store via aref.
   Case 3: device-vector component write via semantic-extract-value target.
     Sub-case A — aggregate is a local var: load-insertelement-store on the alloca.
     Sub-case B — aggregate is a cell deref: load-insertelement-store via the cell pointer."
  (let* ((target-node (semantic-set!-target-node node))
         (value-node  (semantic-set!-value-node node))
         (new-val     (generate-node-ir value-node builder module var-env
                                        di-builder di-scope location-map))
         (new-val     (extract-primary-value builder new-val
                                             (semantic-node-type value-node))))

    (cond
     ;; Case 1: Variable assignment.  We need the ALLOCA, not the loaded value.
     ((semantic-var-read-p target-node)
       (let* ((var-name (semantic-var-read-name target-node))
              (var-ptr  (gethash var-name var-env)))
         (unless var-ptr
           (error "Compiler error in set!: Variable ~a not found in environment."
                  var-name))
         (llvm-build-store builder new-val var-ptr)
         (values new-val nil)))

     ;; Case 2: Array/Pointer assignment  (set! (aref x i) v)  or  (set! (~ cell) v)
     ((semantic-aref-p target-node)
       (multiple-value-bind (val loc ptr)
           (generate-node-ir target-node builder module var-env
                              di-builder di-scope location-map)
         (declare (ignore val loc))
         (unless ptr
           (error "Compiler error in set!: Target ~a did not return an address."
                  target-node))
         (llvm-build-store builder new-val ptr)
         (values new-val nil)))

     ;; Case 3: Device-vector component write
     ;;   (set! (x~ local-var)   val)  — sub-case A: load-insert-store on alloca
     ;;   (set! (x~ (~ cell))    val)  — sub-case B: load-insert-store via cell ptr
     ((semantic-extract-value-p target-node)
       (let* ((agg-node (semantic-extract-value-aggregate-node target-node))
              (index    (semantic-extract-value-index target-node))
              (i32-idx  (llvm-const-int (llvm-int32-type) index nil)))
         (cond
          ;; Sub-case A: aggregate is a local variable (alloca in var-env)
          ((semantic-var-read-p agg-node)
            (let* ((var-name   (semantic-var-read-name agg-node))
                   (alloca     (gethash var-name var-env))
                   (vec-type   (crisp-type-to-llvm-type
                                (semantic-node-type agg-node) module))
                   (loaded-vec (llvm-build-load2 builder vec-type alloca
                                                 (format nil "~a_load" var-name)))
                   (new-vec    (llvm-build-insert-element builder loaded-vec
                                                          new-val i32-idx "vec_ins")))
              (log:debug "set! (x~~ local) sub-case A: var=~a index=~a" var-name index)
              (llvm-build-store builder new-vec alloca)
              (values new-vec nil)))

          ;; Sub-case B: aggregate is a cell dereference — load-modify-store
          ((semantic-aref-p agg-node)
            (multiple-value-bind (loaded-vec _loc cell-ptr)
                (generate-node-ir agg-node builder module var-env
                                  di-builder di-scope location-map)
              (declare (ignore _loc))
              (unless cell-ptr
                (error "Compiler error: (set! (x~ (~ cell)) val) — aref gave no pointer."))
              (log:debug "set! (x~~ (~~ cell)) sub-case B: index=~a" index)
              (let ((new-vec (llvm-build-insert-element builder loaded-vec
                                                        new-val i32-idx "vec_ins")))
                (llvm-build-store builder new-vec cell-ptr)
                (values new-vec nil))))

          (t (error "Unsupported aggregate kind in (set! (x~ ...) val): ~a" agg-node)))))

     (t (error "Unsupported target for set! codegen: ~a" target-node)))))




(defmethod generate-node-ir ((node semantic-struct-member-update) builder module var-env di-builder di-scope location-map)
  "Generates IR for updating a struct member: inserts value into struct and returns new struct.
   Casts the new value to match the field's LLVM type if they differ (e.g. i32 -> i64)."
  (let* ((struct-node  (semantic-struct-member-update-struct-node node))
         (member-index (semantic-struct-member-update-member-index node))
         (value-node   (semantic-struct-member-update-value-node node))
         ;; Generate the ORIGINAL struct value (load it)
         (struct-val (generate-node-ir struct-node builder module var-env di-builder di-scope location-map))
         ;; Generate the NEW member value
         (new-member-val-raw (generate-node-ir value-node builder module var-env di-builder di-scope location-map))
         (new-member-val (extract-primary-value builder new-member-val-raw (semantic-node-type value-node)))
         ;; Determine expected field LLVM type by extracting the existing member
         (existing-member (crisp.llvm-bindings:llvm-build-extract-value builder struct-val member-index "existing_field"))
         (expected-type   (crisp.llvm-bindings:llvm-type-of existing-member))
         (actual-type     (crisp.llvm-bindings:llvm-type-of new-member-val))
         ;; Cast if both are integers of different widths
         (cast-val
          (let ((expected-kind (crisp.llvm-bindings:llvm-get-type-kind expected-type))
                (actual-kind   (crisp.llvm-bindings:llvm-get-type-kind actual-type)))
            ;; Integer type kind = 8 in LLVM
            (if (and (= expected-kind 8) (= actual-kind 8))
                (let ((expected-width (crisp.llvm-bindings::llvm-get-int-type-width expected-type))
                      (actual-width   (crisp.llvm-bindings::llvm-get-int-type-width actual-type)))
                  (cond
                   ((= expected-width actual-width) new-member-val)
                   ((> expected-width actual-width)
                    (log:debug "struct-member-update: zext from ~a to ~a bits at index ~a" actual-width expected-width member-index)
                    (crisp.llvm-bindings:llvm-build-zext builder new-member-val expected-type "field_cast"))
                   (t
                    (log:debug "struct-member-update: trunc from ~a to ~a bits at index ~a" actual-width expected-width member-index)
                    (crisp.llvm-bindings:llvm-build-trunc builder new-member-val expected-type "field_cast"))))
                ;; Non-integer types: use as-is (pointer/float fields shouldn't need casting here)
                new-member-val)))
         ;; Insert the (possibly cast) value
         (new-struct-val (crisp.llvm-bindings:llvm-build-insert-value builder struct-val cast-val member-index "struct_update")))

    ;; Runtime bounds check: when *runtime-checks-enabled*, verify the new value doesn't
    ;; exceed the storage capacity.
    ;;   CELL,   member-index=1 (offset, bytes): cast-val < extractvalue(parent, 1)
    ;;   TENSOR, member-index=4 (length, elems): cast-val * sizeof(elem) <= extractvalue(parent, 1)
    (when *runtime-checks-enabled*
      (let* ((struct-type (semantic-struct-member-update-type node))
             (resolved-type (if (symbolp struct-type)
                                (unmangle-template-struct-name struct-type)
                                struct-type))
             (sh-head (when (and (consp resolved-type) (symbolp (first resolved-type)))
                        (first resolved-type)))
             (is-cell   (and sh-head (string-equal (symbol-name sh-head) "CELL")))
             (is-tensor (and sh-head (not is-cell)
                             (member (symbol-name sh-head) '("TENSOR" "VECTOR" "MATRIX")
                                     :test #'string-equal)))
             ;; Only check cell-offset (index 1) and tensor-length (index 4)
             (should-check (or (and is-cell   (= member-index 1))
                               (and is-tensor (= member-index 4)))))
        (when should-check
          (let* (;; Extract parent storage byte-capacity: extractvalue(extractvalue(struct_val,0),1)
                 (parent-val    (llvm-build-extract-value builder struct-val 0 "rt_parent"))
                 (storage-bytes (llvm-build-extract-value builder parent-val 1 "rt_capacity"))
                 ;; For cell offset (bytes): compare cast-val < storage-bytes  [strict less-than]
                 ;; For tensor length (elems): compare cast-val*sizeof(elem) <= storage-bytes
                 (check-lhs
                  (if is-cell
                      cast-val
                      (let* ((elem-type-sym (second resolved-type))
                             (elem-llvm-t   (crisp-type-to-llvm-type elem-type-sym module))
                             (elem-size     (llvm-size-of elem-llvm-t)))
                        (llvm-build-mul builder cast-val elem-size "rt_total_bytes"))))
                 (pred  (if is-cell +llvm-int-ult+ +llvm-int-ule+))
                 (cmp   (llvm-build-icmp builder pred check-lhs storage-bytes "rt_bounds_ok"))
                 (curr-fn    (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
                 (trap-block (llvm-append-basic-block curr-fn "rt_trap"))
                 (ok-block   (llvm-append-basic-block curr-fn "rt_ok")))
            ;; cmp=true means in-bounds → go to ok; false means OOB → go to trap
            (llvm-build-cond-br builder cmp ok-block trap-block)
            ;; Trap block: call llvm.trap then fall through (unreachable in practice)
            (llvm-position-builder-at-end builder trap-block)
            (%handle-die-intrinsic builder module)
            (llvm-build-br builder ok-block)
            ;; Resume in ok block
            (llvm-position-builder-at-end builder ok-block)
            (log:debug "rt-bounds-check emitted: ~a member-index=~a" sh-head member-index)))))

    (values new-struct-val nil)))





;;; =========================================================
;;; Fix (bug 029): cell-of-array and cell-of-struct-with-array write-back
;;;
;;; src/codegen.lisp — generate-node-ir (semantic-aref)
;;;
;;; Root cause: in the (array T N) branch, when array-node is a nested expression
;;; (e.g. (~ c) for a cell-of-array), the old code called generate-node-ir and
;;; captured only the primary return value (the loaded array aggregate). It then
;;; checked whether that value was a pointer type — but it never is, because
;;; generate-node-ir for a cell aref returns the LOADED VALUE as primary, with
;;; the addrspace(1) pointer as the THIRD return value.
;;;
;;; So the old code always fell into the "spill to local alloca" branch, and any
;;; subsequent store went to that local copy, never back to GPU memory.
;;;
;;; Fix: use multiple-value-bind to capture all three returns from the inner
;;; generate-node-ir call. If the third return (sub-ptr) is non-nil, use it
;;; directly as arr-ptr — it is already the correct addrspace(1) pointer into
;;; the cell's USM allocation. Only fall back to the pointer-value check or
;;; the alloca spill if sub-ptr is nil.
;;; =========================================================


(defun %aref-cell-spec (array-type)
  "ARRAY-TYPE canonicalized for semantic-aref's dispatch: a (CELL ...) / (TENSOR ...) spec, unmangled
   from a template-struct name where it is one."
  (let* ((resolved (resolve-type-alias array-type))
         (canon    (canonicalize-type-specifier resolved)))
    (cond
     ((and (listp canon) (symbolp (first canon))
           (string-equal (symbol-name (first canon)) "CELL")) canon)
     ((and (listp canon) (= (length canon) 1) (symbolp (first canon)))
      (unmangle-template-struct-name (first canon)))
     ((symbolp canon)
      (unmangle-template-struct-name canon))
     (t canon))))

(defun %aref-fixed-array-ir (array-node array-type index-val builder module var-env
                             di-builder di-scope location-map)
  "semantic-aref Case 2: an (array T N) fixed-size array -- GEP into its alloca (or an inline struct
   field, or an inner aref's pointer).  Returns (values loaded nil elem-ptr)."
  (let* ((resolved-arr-type (resolve-type-alias array-type))
         (elem-type-spec    (second resolved-arr-type))
         (count-raw         (third  resolved-arr-type))
         (count             (etypecase count-raw
                              (integer count-raw)
                              (symbol  (parse-integer (symbol-name count-raw)))))
         (elem-llvm-type    (crisp-type-to-llvm-type elem-type-spec module))
         (arr-llvm-type     (crisp.llvm-bindings::llvm-array-type elem-llvm-type count))
         (arr-ptr
          (let ((inline-ptr (%try-inline-struct-array-field-ptr
                             array-node builder module var-env
                             di-builder di-scope location-map)))
            (if inline-ptr
                inline-ptr
                (if (semantic-var-read-p array-node)
                    (let ((alloca (gethash (semantic-var-read-name array-node) var-env)))
                      (unless alloca
                        (error "array aref: variable ~a not found in var-env"
                               (semantic-var-read-name array-node)))
                      alloca)
                    (multiple-value-bind (sub-val _loc sub-ptr)
                        (generate-node-ir array-node builder module var-env
                                          di-builder di-scope location-map)
                      (declare (ignore _loc))
                      (cond
                       (sub-ptr
                        (log:info "array-aref: using sub-ptr from inner aref (bug 029 path)")
                        sub-ptr)
                       ((llvm-type-kind-is-pointer? (llvm-type-of sub-val))
                        sub-val)
                       (t
                        (let ((slot (llvm-build-alloca builder arr-llvm-type "arr_tmp")))
                          (llvm-build-store builder sub-val slot)
                          slot))))))))
         (idx-i64 (llvm-build-sext builder index-val (llvm-int64-type) "arr_idx")))

    (log:info "array-aref: type=(array ~a ~a) ptr=~a idx=~a"
              elem-type-spec count arr-ptr idx-i64)

    (cffi:with-foreign-object (indices :pointer 2)
      (setf (cffi:mem-aref indices :pointer 0)
            (llvm-const-int (llvm-int32-type) 0 nil))
      (setf (cffi:mem-aref indices :pointer 1) idx-i64)
      (let* ((elem-ptr (llvm-build-in-bounds-gep2
                        builder arr-llvm-type arr-ptr indices 2 "arr_elem_ptr"))
             (loaded   (llvm-build-load2 builder elem-llvm-type elem-ptr "arr_elem")))
        (values loaded nil elem-ptr)))))

(defun %aref-tensor-ir (array-node cell-spec element-type index-val builder module var-env
                        di-builder di-scope location-map)
  "semantic-aref Case 3: a TENSOR.  The flat element index already folds in offsets and strides; the
   element pointer is a typed `getelementptr inbounds T, base, index` off the parent storage's base
   pointer (SROA field 0 of field 0) -- typed, so a constant term of the index folds into the access's
   immediate offset.  A read of a read-only kernel-parameter tensor gets !invariant.load.
   Endeavour 217: when ARRAY-NODE addresses a swizzled tile (*217-node-shift*), the byte offset is
   swizzled first (%217-swizzle-gep).
   Returns (values loaded nil ptr)."
  (let* ((tensor-val     (generate-node-ir array-node builder module var-env
                                           di-builder di-scope location-map))
         (elem-type-spec element-type)
         (elem-llvm-type (crisp-type-to-llvm-type elem-type-spec module))
         (mangled-name   (mangle-template-struct-name (first cell-spec)
                                                      (rest cell-spec)))
         (mark-invariant-p (%array-node-readonly-tensor-param-p array-node))
         (swz (gethash array-node *217-node-shift*)))
    (log:info "semantic-aref tensor: struct=~a elem=~a invariant=~a swizzle=~a"
              mangled-name elem-type-spec mark-invariant-p swz)
    (ensure-struct-llvm-type mangled-name)
    (let* ((parent-val  (llvm-build-extract-value builder tensor-val 0 "t_parent_val"))
           (base-ptr    (llvm-build-extract-value builder parent-val 0 "t_base_ptr"))
           ;; flat element index already incorporates offsets and strides
           (flat-i64    (llvm-build-sext builder index-val (llvm-int64-type) "t_flat_i64")))
      (when (and swz (/= (%ptr-as base-ptr) 3))
        (error 'crisp-compiler-error
               :message (format nil "Endeavour 217 internal: a swizzled tile's base is in addrspace(~a), not shared memory (3)."
                                (%ptr-as base-ptr))))
      (cffi:with-foreign-object (indices :pointer 1)
        (setf (cffi:mem-aref indices :pointer 0) flat-i64)
        (let* ((t-ptr  (if swz
                           (%217-swizzle-gep builder base-ptr
                                             (llvm-build-mul builder flat-i64 (llvm-size-of elem-llvm-type) "swz_bytes")
                                             swz)
                           (llvm-build-in-bounds-gep2
                            builder elem-llvm-type base-ptr indices 1 "t_ptr")))
               (loaded (llvm-build-load2 builder elem-llvm-type t-ptr "t_elem")))
          (when mark-invariant-p
            (%attach-invariant-load loaded module))
          (values loaded nil t-ptr))))))

(defun %aref-cell-ir (array-node cell-spec element-type index-val builder module var-env
                      di-builder di-scope location-map)
  "semantic-aref Case 1: a CELL.  The element pointer is the parent storage's base pointer plus the
   cell's byte offset plus index * sizeof.  Returns (values loaded nil ptr)."
  (let* ((cell-val       (generate-node-ir array-node builder module var-env
                                           di-builder di-scope location-map))
         (elem-type-spec element-type)
         (elem-llvm-type (crisp-type-to-llvm-type elem-type-spec module))
         (mangled-struct-name (mangle-template-struct-name (first cell-spec)
                                                            (rest cell-spec))))
    (log:info "semantic-aref: Resolving cell struct: ~a" mangled-struct-name)
    (ensure-struct-llvm-type mangled-struct-name)
    (log:info "semantic-aref: Using ExtractValue to access Cell Record members.")
    (let* ((parent-val   (llvm-build-extract-value builder cell-val 0 "parent_val"))
           (base-ptr     (llvm-build-extract-value builder parent-val 0 "base_ptr"))
           (cell-offset  (llvm-build-extract-value builder cell-val 1 "cell_offset"))
           (elem-size    (llvm-size-of elem-llvm-type))
           (index-i64    (llvm-build-sext builder index-val (llvm-int64-type) "index_i64"))
           (index-bytes  (llvm-build-mul builder index-i64 elem-size "index_bytes"))
           (total-offset (llvm-build-add builder cell-offset index-bytes "total_offset")))
      (cffi:with-foreign-object (indices :pointer 1)
        (setf (cffi:mem-aref indices :pointer 0) total-offset)
        (let* ((final-ptr-i8 (llvm-build-in-bounds-gep2
                              builder (llvm-int8-type) base-ptr indices 1 "final_ptr_i8"))
               (ptr-as       (llvm-get-pointer-address-space
                              (llvm-type-of final-ptr-i8)))
               (target-ptr   (llvm-build-bit-cast
                              builder final-ptr-i8
                              (llvm-pointer-type elem-llvm-type ptr-as) "target_ptr"))
               (loaded-val   (llvm-build-load2
                              builder elem-llvm-type target-ptr "val")))
          (values loaded-val nil target-ptr))))))

(defmethod generate-node-ir ((node semantic-aref) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for array/cell/tensor element access (aref / ~ / ~ref~).
   Case 2: (array T N) fixed-size array — GEP into alloca (%aref-fixed-array-ir).
   Case 3: TENSOR — parent.address from SROA field 0; byte-off = flat_idx * sizeof(elem);
     GEP i8* + byte-off, bitcast, load.  Load gets !invariant.load when
     ARRAY-NODE is a direct ref to a read-only kernel-param tensor (%aref-tensor-ir).
   Case 1: CELL (%aref-cell-ir).
   Returns (values loaded-val nil elem-ptr) so set! can store through the pointer."
  (let* ((array-node   (semantic-aref-array-node node))
         (index-node   (semantic-aref-index-node node))
         (array-type   (let ((raw (semantic-node-type array-node)))
                         (if (and (listp raw) (= (length raw) 1) (listp (first raw)))
                             (first raw)
                             raw)))
         (element-type (semantic-aref-type node))
         (index-val    (generate-node-ir index-node builder module var-env
                                         di-builder di-scope location-map))
         (cell-spec    (%aref-cell-spec array-type)))
    (multiple-value-bind (loaded-val _loc target-ptr)
        (cond
         ((%array-type-p (resolve-type-alias array-type))
          (%aref-fixed-array-ir array-node array-type index-val builder module var-env
                                di-builder di-scope location-map))
         ((and (listp cell-spec) (symbolp (first cell-spec))
               (string-equal (symbol-name (first cell-spec)) "TENSOR"))
          (%aref-tensor-ir array-node cell-spec element-type index-val builder module var-env
                           di-builder di-scope location-map))
         ((and (listp cell-spec) (symbolp (first cell-spec))
               (string-equal (symbol-name (first cell-spec)) "CELL"))
          (%aref-cell-ir array-node cell-spec element-type index-val builder module var-env
                         di-builder di-scope location-map))
         (t (error "generate-node-ir semantic-aref: Unsupported array type: ~a (unmangled: ~a)"
                   array-type cell-spec)))
      (declare (ignore _loc))
      (when (gethash node *volatile-var-reads*)
        (log:debug "aref marked volatile (IGC workaround)")
        (crisp.llvm-bindings::llvm-set-volatile loaded-val 1))
      (values loaded-val nil target-ptr))))
(defmethod generate-node-ir ((node semantic-sizeof) builder module var-env di-builder di-scope location-map)
  "Generates IR for a sizeof(T) expression. Returns an i64 constant."
  (declare (ignore builder var-env di-builder di-scope location-map))
  (log:info "Generating SIZEOF IR for type node: ~s" node)
  (let* ((target-type-spec (semantic-sizeof-target-type node))
         (llvm-type (crisp-type-to-llvm-type target-type-spec module))
         (size-val (llvm-size-of llvm-type)))
    ;; size-val is an LLVM Value (ConstantInt), so it's ready to use.
    (values size-val nil)))

(defmethod generate-node-ir ((node null) builder module var-env di-builder di-scope location-map)
  "Explict handler for NIL nodes (e.g. empty body return values or missing value nodes)."
  (declare (ignore builder module var-env di-builder di-scope location-map))
  (values nil))


(defun %dvec-coerce-element-ir (elem-node comp-type comp-llvm-type builder module var-env di-builder di-scope location-map)
  "Generates the LLVM value for one element of a ##(...) literal.
   If the element type already matches COMP-TYPE, generates normally.
   If the element is a plain-int or plain-float constant being coerced to
   a different integral/float type, produces the correctly-typed constant
   directly without emitting a conversion instruction."
  (let ((elem-type (semantic-node-type elem-node)))
    (if (eq elem-type comp-type)
        ;; Exact match — generate normally
        (nth-value 0 (generate-node-ir elem-node builder module var-env
                                       di-builder di-scope location-map))
        ;; Coercion needed — only constant literals are supported here
        (if (typep elem-node 'semantic-literal)
            (let* ((val (semantic-literal-value elem-node))
                   (ct  (gethash comp-type *crisp-types*)))
              (cond
                ((member (crisp-type-category ct) '(:signed-int :unsigned-int))
                 (llvm-const-int comp-llvm-type val nil))
                ((eq (crisp-type-category ct) :float)
                 (llvm-const-real comp-llvm-type (coerce val 'double-float)))
                (t
                 (error "##(...): cannot coerce element of type ~a to ~a" elem-type comp-type))))
            (error "##(...): non-literal element of type ~a cannot be coerced to ~a"
                   elem-type comp-type)))))

(defmethod generate-node-ir ((node semantic-device-vec-literal) builder module var-env di-builder di-scope location-map)
  "Generates LLVM IR for a ##(...) device vector literal via insertelement chain."
  (let* ((vec-type-sym  (semantic-device-vec-literal-vec-type node))
         (elem-type-sym (semantic-device-vec-literal-element-type node))
         (elements      (semantic-device-vec-literal-elements node))
         (llvm-vec-type (crisp-type-to-llvm-type vec-type-sym module))
         (llvm-elem-type (crisp-type-to-llvm-type elem-type-sym module))
         ;; Start from an undef vector and fold insertions left-to-right
         (result (llvm-get-undef llvm-vec-type)))
    (log:debug "generate-node-ir dvec: ~a" vec-type-sym)
    (loop for elem-node in elements
          for i from 0
          do (let* ((elem-ir (%dvec-coerce-element-ir elem-node elem-type-sym llvm-elem-type
                                                      builder module var-env
                                                      di-builder di-scope location-map))
                    (idx-ir  (llvm-const-int (llvm-int32-type) i nil))
                    (name    (format nil "dvec_~a" i)))
               (setf result
                     (llvm-build-insert-element builder result elem-ir idx-ir name))))
    (values result nil)))



(defun %mv-build-const-i64-array (builder rank values)
  "Build an LLVM [rank x i64] constant array from a list of integers.
   If VALUES is shorter than rank, remaining slots are filled with 0."
  (let* ((i64      (llvm-int64-type))
             (arr-type (llvm-array-type i64 rank))
             (undef    (llvm-get-undef arr-type)))
    (loop for k from 0 below rank
             with result = undef
             for v = (or (nth k values) 0)
             do (setf result
                      (llvm-build-insert-value builder result
                                               (llvm-const-int i64 v nil)
                                               k (format nil "arr_~d" k)))
             finally (cl:return result))))

(defun %mv-build-zero-i64-array (rank)
  "Build a constant all-zero [rank x i64] array."
  (llvm-const-null (llvm-array-type (llvm-int64-type) rank)))

(defun %mv-bump-ptr (builder base-ptr offset-bytes addr-space)
  "GEP base-ptr by offset-bytes (an i64 LLVM value).
   Returns the new ptr in the same address space."
  (declare (ignore addr-space))
  (cffi:with-foreign-object (indices :pointer 1)
    (setf (cffi:mem-aref indices :pointer 0) offset-bytes)
    (let* ((ptr-i8 (llvm-build-in-bounds-gep2
                       builder (llvm-int8-type) base-ptr indices 1 "mv_bumped_i8"))
               (ptr-as (llvm-get-pointer-address-space (llvm-type-of ptr-i8))))
      (declare (ignore ptr-as))
      ptr-i8)))

(defun %mv-build-storage (builder module addr-space src-parent new-ptr new-bytesize)
  "Build a new STORAGE_{addr} struct value from ptr and bytesize."
  (declare (ignore src-parent))
  (let* ((storage-type (crisp-type-to-llvm-type `(storage ,addr-space) module))
             (s0 (llvm-build-insert-value builder (llvm-get-undef storage-type)
                                          new-ptr 0 "mv_storage_ptr"))
             (s1 (llvm-build-insert-value builder s0 new-bytesize 1 "mv_storage_bs")))
    s1))




(defun %mv-emit-bounds-check (builder module rank explicit-len offset-elems offset-bytes elem-size
                              src-bytesize)
  "--runtime-checks: trap unless offset_bytes + view_bytes <= the source's byte size.
   view_bytes = len_elems * sizeof(elem): 1 element for make-cell, the explicit length when given,
   else 1 (an auto-length view only has to fit its offset)."
  (let* ((len-elems (cond ((= rank 0) 1)
                          (explicit-len explicit-len)
                          (t 1)))
         (len-bytes    (llvm-build-mul builder
                                       (llvm-const-int (llvm-int64-type) len-elems nil)
                                       elem-size "mv_len_bytes"))
         (required     (llvm-build-add builder offset-bytes len-bytes "mv_required"))
         (cmp          (llvm-build-icmp builder +llvm-int-ule+
                                        required src-bytesize "mv_bounds_ok"))
         (curr-fn      (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (trap-block   (llvm-append-basic-block curr-fn "mv_trap"))
         (ok-block     (llvm-append-basic-block curr-fn "mv_ok")))
    (llvm-build-cond-br builder cmp ok-block trap-block)
    (llvm-position-builder-at-end builder trap-block)
    (%handle-die-intrinsic builder module)
    (llvm-build-br builder ok-block)
    (llvm-position-builder-at-end builder ok-block)
    (log:debug "make-view rt-bounds-check emitted: rank=~a offset=~a len=~a"
               rank offset-elems len-elems)))

(defun %mv-cell-value (builder module addr-space src-parent src-ptr src-bytesize offset-elems
                       elem-size result-undef)
  "make-cell (rank 0): { STORAGE, byte-offset-i64 } -- the SOURCE's storage, unbumped, and the offset in
   bytes."
  (let* ((orig-storage (%mv-build-storage builder module addr-space
                                          src-parent src-ptr src-bytesize))
         (byte-offset-val
          (if (zerop offset-elems)
              (llvm-const-int (llvm-int64-type) 0 nil)
              (llvm-build-mul builder
                              (llvm-const-int (llvm-int64-type) offset-elems nil)
                              elem-size "mv_cell_off_bytes")))
         (c0 (llvm-build-insert-value builder result-undef orig-storage 0 "mv_cell_parent")))
    (llvm-build-insert-value builder c0 byte-offset-val 1 "mv_cell_offset")))

(defun %mv-tensor-value (builder rank strides extents explicit-len new-bytesize elem-size
                         result-undef new-storage)
  "make-vector / -matrix / -tensor (rank >= 1): { STORAGE, offsets (zero), strides, extents, length },
   strides row-major unless given, length explicit or bytes / sizeof(elem)."
  (let* ((zero-offsets (%mv-build-zero-i64-array rank))
         (stride-vals (or strides (%mv-row-major-strides (or extents (make-list rank :initial-element 1)))))
         (stride-arr  (%mv-build-const-i64-array builder rank stride-vals))
         (extent-vals (or extents (make-list rank :initial-element 0)))
         (extent-arr  (%mv-build-const-i64-array builder rank extent-vals))
         (length-val
          (if explicit-len
              (llvm-const-int (llvm-int64-type) explicit-len nil)
              (llvm-build-udiv builder new-bytesize elem-size "mv_auto_len")))
         (t0 (llvm-build-insert-value builder result-undef new-storage  0 "mv_t_parent"))
         (t1 (llvm-build-insert-value builder t0 zero-offsets  1 "mv_t_offsets"))
         (t2 (llvm-build-insert-value builder t1 stride-arr    2 "mv_t_strides"))
         (t3 (llvm-build-insert-value builder t2 extent-arr    3 "mv_t_extents")))
    (llvm-build-insert-value builder t3 length-val    4 "mv_t_length")))

(defmethod generate-node-ir ((node semantic-make-view)
                               builder module var-env
                               di-builder di-scope location-map)
  "Generates IR for make-cell / make-vector / make-matrix / make-tensor.
   Extended: emits a bounds-check (llvm.trap) when *runtime-checks-enabled* is T."
  (let* ((result-type   (semantic-make-view-type node))
             (src-node      (semantic-make-view-source-node node))
             (elem-type-sym (semantic-make-view-element-type node))
             (rank          (semantic-make-view-rank node))
             (offset-elems  (or (semantic-make-view-offset node) 0))
             (explicit-len  (semantic-make-view-length node))
             (extents       (semantic-make-view-extents node))
             (strides       (semantic-make-view-strides node))

             (src-val (generate-node-ir src-node builder module var-env
                                        di-builder di-scope location-map))

             (src-parent   (llvm-build-extract-value builder src-val 0 "mv_src_parent"))
             (src-ptr      (llvm-build-extract-value builder src-parent 0 "mv_src_ptr"))
             (src-bytesize (llvm-build-extract-value builder src-parent 1 "mv_src_bs"))

             (elem-llvm-type (crisp-type-to-llvm-type elem-type-sym module))
             (elem-size      (llvm-size-of elem-llvm-type))

             ;; Endeavor 138: a RUNTIME offset (offset-node) overrides the compile-time one —
             ;; this is what lets (ring-get ring i) bump to slot i for a runtime i.  When it is
             ;; present we must always bump (we cannot constant-fold the zero case away).
             (offset-node   (semantic-make-view-offset-node node))
             (runtime-off   (when offset-node
                              (%coerce-to-i64 builder
                                (generate-node-ir offset-node builder module var-env
                                                  di-builder di-scope location-map))))
             (offset-bytes
              (cond
                (runtime-off (llvm-build-mul builder runtime-off elem-size "mv_off_bytes_rt"))
                ((zerop offset-elems) (llvm-const-int (llvm-int64-type) 0 nil))
                (t (llvm-build-mul builder
                                   (llvm-const-int (llvm-int64-type) offset-elems nil)
                                   elem-size "mv_off_bytes"))))
             (new-ptr
              (if (and (null runtime-off) (zerop offset-elems))
                  src-ptr
                  (%mv-bump-ptr builder src-ptr offset-bytes
                                (%mv-source-addr (list (first result-type) nil
                                                       (third result-type))))))
             (new-bytesize
              (if (and (null runtime-off) (zerop offset-elems))
                  src-bytesize
                  (llvm-build-sub builder src-bytesize offset-bytes "mv_new_bs")))

             (addr-space (cond ((string-equal (symbol-name (first result-type)) "CELL")
                                (third result-type))
                               (t (fourth result-type))))

             (new-storage (%mv-build-storage builder module addr-space
                                             src-parent new-ptr new-bytesize))

             (mangled-name (mangle-template-struct-name (first result-type)
                                                        (rest result-type)))
             (result-struct-type (ensure-struct-llvm-type mangled-name))
             (result-undef (llvm-get-undef result-struct-type)))

    (log:info "make-view: op=~a rank=~d elem=~a mangled=~a offset=~d"
              (first result-type) rank elem-type-sym mangled-name offset-elems)

    ;; Runtime bounds check: verify (offset_bytes + view_bytes) <= src_bytesize.
    ;; view_bytes = len_elems * sizeof(elem):
    ;;   make-cell: 1 element
    ;;   make-vector/matrix/tensor with explicit-len: that count
    ;;   auto-length: 1 element (just verify offset fits)
    (when *runtime-checks-enabled*
      (%mv-emit-bounds-check builder module rank explicit-len offset-elems offset-bytes
                             elem-size src-bytesize))

    (cond

     ;; ── cell (rank=0): { STORAGE, byte-offset-i64 } ──────────────────
     ((= rank 0)
      (%mv-cell-value builder module addr-space src-parent src-ptr src-bytesize offset-elems
                      elem-size result-undef))

     ;; ── tensor/vector/matrix (rank>=1) ────────────────────────────────
     (t
      (%mv-tensor-value builder rank strides extents explicit-len new-bytesize elem-size
                        result-undef new-storage)))))



(defun %184-device-sync-scope (module)
  "The sync-scope ID of \"device\" in MODULE's context -- the scope every Crisp atomic uses (184).
   DEVICE is the floor, not a preference: fence-fence synchronisation with a relaxed atomic needs the
   atomic's scope to include the fences' (mem-fence is device scope on both backends).  Spelled
   \"device\" because both NVPTX and llvm-spirv honour it; llvm-spirv silently turns \"agent\" into
   CrossDevice."
  (let ((name "device"))
    (crisp.llvm-bindings::llvm-get-sync-scope-id
     (crisp.llvm-bindings::llvm-get-module-context module) name (length name))))

(defun %195-atomic-alignment (elem-type)
  "Endeavour 195.  The byte alignment of an atomic access to an ELEM-TYPE element (its own size).  LLVM
   requires an explicit alignment on every atomic load and store."
  (let ((bits (nth-value 1 (%hw-type-parts elem-type))))
    (if bits (floor bits 8) 4)))

(defun %195-make-relaxed-device (inst module elem-type)
  "Endeavour 195.  Turn the plain load / store INST into an atomic one: monotonic (relaxed) at the
   \"device\" sync scope -- the 184 rule -- aligned to its own size."
  (llvm-set-ordering inst 2)                                   ; LLVMAtomicOrderingMonotonic
  (crisp.llvm-bindings::llvm-set-atomic-sync-scope-id inst (%184-device-sync-scope module))
  (crisp.llvm-bindings::llvm-set-alignment inst (%195-atomic-alignment elem-type))
  inst)

(defun %195-build-atomic-load (builder module ptr llvm-type elem-type)
  "Endeavour 195.  `load atomic LLVM-TYPE, PTR syncscope(\"device\") monotonic` -- atomic-load."
  (log:debug "195 atomic-load: ~a element" elem-type)
  (%195-make-relaxed-device (llvm-build-load2 builder llvm-type ptr "atomic_load") module elem-type))

(defun %195-build-atomic-store (builder module ptr val elem-type)
  "Endeavour 195.  `store atomic VAL, PTR syncscope(\"device\") monotonic` -- atomic-store!."
  (log:debug "195 atomic-store!: ~a element" elem-type)
  (%195-make-relaxed-device (llvm-build-store builder val ptr) module elem-type))

(defmethod generate-node-ir ((node semantic-atomic-rmw) builder module var-env
                              di-builder di-scope location-map)
  "Generates IR for atomic RMW operations (atomic-add!, atomic-sub!, etc.).
Returns the old value at the target location (fetch-and-op semantics).
LLVM AtomicRMWBinOp enum: xchg=0 add=1 sub=2 max=7 min=8 umax=9 umin=10
                           fadd=11 fsub=12 fmax=13 fmin=14
Endeavour 184: RELAXED (monotonic) at DEVICE scope -- see %184-device-sync-scope.  Ordering is
never implied by an atomic; it comes only from an explicit mem-fence.
Endeavour 195: op :load (atomic-load) and :store (atomic-store!) ride on this node too (D-195-5); they
become `load atomic` / `store atomic`, built by %195-build-atomic-load / -store, at the same order and scope."
  (let* ((target-aref     (semantic-atomic-rmw-target-node node))
         (delta-node      (semantic-atomic-rmw-delta-node node))
         (op              (semantic-atomic-rmw-op node))
         (elem-type       (semantic-atomic-rmw-type node))
         (elem-crisp-type (gethash elem-type *crisp-types*))
         (is-float        (and elem-crisp-type
                               (eq (crisp-type-category elem-crisp-type) :float)))
         (is-unsigned     (and elem-crisp-type
                               (eq (crisp-type-category elem-crisp-type) :unsigned-int))))

    ;; Get the GEP pointer from the target aref (3rd return value)
    (multiple-value-bind (aref-val aref-loc ptr)
        (generate-node-ir target-aref builder module var-env di-builder di-scope location-map)
      (declare (ignore aref-loc))
      (unless ptr
        (error "Compiler error in atomic ~(~a~): target ~a did not produce an address pointer"
               op target-aref))
      ;; Endeavour 195: atomic-load / atomic-store! -- no RMW opcode, no delta to combine.  The aref's
      ;; own plain load (AREF-VAL) is dead; it is used only for its LLVM type.
      (case op
        (:load
         (return-from generate-node-ir
           (values (%195-build-atomic-load builder module ptr (llvm-type-of aref-val)
                                           (semantic-aref-type target-aref))
                   nil)))
        (:store
         (let* ((store-type (semantic-aref-type target-aref))
                (raw (generate-node-ir delta-node builder module var-env di-builder di-scope location-map))
                (val (extract-primary-value builder raw store-type)))
           (%195-build-atomic-store builder module ptr val store-type)
           (return-from generate-node-ir (values val nil)))))

      ;; Compute the delta value
      (let* ((delta-raw (generate-node-ir delta-node builder module var-env
                                          di-builder di-scope location-map))
             (delta-val (extract-primary-value builder delta-raw elem-type))
             ;; Select the LLVM RMW opcode
             ;; Inline integer literals avoid defconstant redefinition issues in overlays.
             (rmw-op (ecase op
                       (:add  (if is-float 11 1))   ;; fadd=11, add=1
                       (:sub  (if is-float 12 2))   ;; fsub=12, sub=2
                       (:min  (cond (is-float 14)   ;; fmin=14
                                    (is-unsigned 10) ;; umin=10
                                    (t 8)))          ;; min=8 (signed)
                       (:max  (cond (is-float 13)   ;; fmax=13
                                    (is-unsigned 9)  ;; umax=9
                                    (t 7)))          ;; max=7 (signed)
                       (:xchg 0))))                 ;; xchg=0

        (log:info "atomic-rmw: op=~a elem-type=~a is-float=~a is-unsigned=~a rmw-op=~a"
                  op elem-type is-float is-unsigned rmw-op)

        (let ((result (crisp.llvm-bindings::llvm-build-atomic-rmw-sync-scope
                       builder rmw-op ptr delta-val
                       2  ;; Endeavour 184: LLVMAtomicOrderingMonotonic (relaxed)
                       (%184-device-sync-scope module))))
          (values result nil))))))


(defun %sv-to-i64 (builder val)
  "Sign-extends VAL to i64 if smaller than 64 bits; returns as-is if already i64.
   Avoids the invalid sext-to-same-width LLVM instruction."
  (let* ((tp   (llvm-type-of val))
         (kind (llvm-get-type-kind tp)))
    (if (= kind 8)  ; integer kind
        (let ((w (crisp.llvm-bindings::llvm-get-int-type-width tp)))
          (cond ((= w 64) val)
                ((< w 64) (llvm-build-sext builder val (llvm-int64-type) "sv_idx64"))
                (t        (llvm-build-trunc builder val (llvm-int64-type) "sv_trunc"))))
        val)))

        
(defmethod generate-node-ir ((node semantic-stride-view)
                              builder module var-env di-builder di-scope location-map)
  "Generates LLVM IR for transpose, col, and row stride-view operations on 2D tensors.
   Produces a new tensor struct value with recomputed offsets, strides, extents, and length.
   :transpose — swaps dim0/dim1 in offsets, strides, and extents; length unchanged.
   :col c     — extracts column c as 1D vector (stride=row-stride, len=height).
   :row r     — extracts row r as 1D vector (stride=col-stride, len=width)."
  (let* ((op          (semantic-stride-view-op node))
         (src-node    (semantic-stride-view-source-node node))
         (idx-node    (semantic-stride-view-index-node node))
         (result-type (semantic-stride-view-type node))

         ;; Generate source tensor value (a fully-loaded struct)
         (src-val  (generate-node-ir src-node builder module var-env
                                     di-builder di-scope location-map))

         ;; Extract source tensor struct fields (physical indices 0–4)
         (src-parent  (llvm-build-extract-value builder src-val 0 "sv_parent"))
         (src-offsets (llvm-build-extract-value builder src-val 1 "sv_offsets"))
         (src-strides (llvm-build-extract-value builder src-val 2 "sv_strides"))
         (src-extents (llvm-build-extract-value builder src-val 3 "sv_extents"))

         ;; Extract individual i64 elements from the 2D [2 x i64] arrays
         (src-off0 (llvm-build-extract-value builder src-offsets 0 "sv_off0"))
         (src-off1 (llvm-build-extract-value builder src-offsets 1 "sv_off1"))
         (src-str0 (llvm-build-extract-value builder src-strides  0 "sv_str0"))
         (src-str1 (llvm-build-extract-value builder src-strides  1 "sv_str1"))
         (src-ext0 (llvm-build-extract-value builder src-extents  0 "sv_ext0"))
         (src-ext1 (llvm-build-extract-value builder src-extents  1 "sv_ext1"))

         ;; Resolve and instantiate the result tensor struct type (on-demand if needed)
         (mangled       (mangle-template-struct-name (first result-type) (rest result-type)))
         (result-llvm-t (crisp-type-to-llvm-type result-type module))
         (result-undef  (llvm-get-undef result-llvm-t))
         (i64           (llvm-int64-type)))

    (log:info "stride-view: op=~a result-type=~a mangled=~a" op result-type mangled)

    (ecase op

      (:transpose
       ;; Transpose swaps dim0↔dim1 in offsets, strides, and extents.
       ;; Length (total elements) is unchanged.
       (let* ((arr2-undef (llvm-get-undef (llvm-array-type i64 2)))
              (src-len    (llvm-build-extract-value builder src-val 4 "sv_t_len"))
              ;; new offsets = [off1, off0]
              (new-off (llvm-build-insert-value builder
                         (llvm-build-insert-value builder arr2-undef src-off1 0 "sv_t_no0")
                         src-off0 1 "sv_t_no1"))
              ;; new strides = [str1, str0]
              (new-str (llvm-build-insert-value builder
                         (llvm-build-insert-value builder arr2-undef src-str1 0 "sv_t_ns0")
                         src-str0 1 "sv_t_ns1"))
              ;; new extents = [ext1, ext0]
              (new-ext (llvm-build-insert-value builder
                         (llvm-build-insert-value builder arr2-undef src-ext1 0 "sv_t_ne0")
                         src-ext0 1 "sv_t_ne1")))
         (let* ((r0 (llvm-build-insert-value builder result-undef src-parent 0 "sv_t_r0"))
                (r1 (llvm-build-insert-value builder r0 new-off  1 "sv_t_r1"))
                (r2 (llvm-build-insert-value builder r1 new-str  2 "sv_t_r2"))
                (r3 (llvm-build-insert-value builder r2 new-ext  3 "sv_t_r3"))
                (r4 (llvm-build-insert-value builder r3 src-len  4 "sv_t_r4")))
           r4)))

      (:col
       ;; Column c slice from 2D matrix M.
       ;; result.offset[0] = M.off0 + M.off1 + c * M.str1  (start of column c)
       ;; result.strides[0] = M.str0  (step between rows in the column)
       ;; result.extents[0] = M.ext0  (height = number of rows)
       ;; result.length     = M.ext0
       (let* ((idx-raw      (generate-node-ir idx-node builder module var-env
                                              di-builder di-scope location-map))
              (idx-i64      (%sv-to-i64 builder idx-raw))
              ;; new offset[0] = off0 + off1 + c * str1
              (c-x-str1  (llvm-build-mul builder idx-i64 src-str1 "sv_c_cxs1"))
              (off1-plus (llvm-build-add builder src-off1 c-x-str1 "sv_c_o1p"))
              (new-off0  (llvm-build-add builder src-off0 off1-plus "sv_c_off0"))
              ;; Build [1 x i64] arrays
              (arr1-undef  (llvm-get-undef (llvm-array-type i64 1)))
              (res-offsets (llvm-build-insert-value builder arr1-undef new-off0  0 "sv_c_roff"))
              (res-strides (llvm-build-insert-value builder arr1-undef src-str0  0 "sv_c_rstr"))
              (res-extents (llvm-build-insert-value builder arr1-undef src-ext0  0 "sv_c_rext")))
         (let* ((r0 (llvm-build-insert-value builder result-undef src-parent   0 "sv_c_r0"))
                (r1 (llvm-build-insert-value builder r0 res-offsets 1 "sv_c_r1"))
                (r2 (llvm-build-insert-value builder r1 res-strides 2 "sv_c_r2"))
                (r3 (llvm-build-insert-value builder r2 res-extents 3 "sv_c_r3"))
                (r4 (llvm-build-insert-value builder r3 src-ext0    4 "sv_c_r4")))
           r4)))

      (:row
       ;; Row r slice from 2D matrix M.
       ;; result.offset[0] = M.off0 + M.off1 + r * M.str0  (start of row r)
       ;; result.strides[0] = M.str1  (step between columns in the row)
       ;; result.extents[0] = M.ext1  (width = number of columns)
       ;; result.length     = M.ext1
       (let* ((idx-raw      (generate-node-ir idx-node builder module var-env
                                              di-builder di-scope location-map))
              (idx-i64      (%sv-to-i64 builder idx-raw))
              ;; new offset[0] = off0 + off1 + r * str0
              (r-x-str0  (llvm-build-mul builder idx-i64 src-str0 "sv_r_rxs0"))
              (off1-plus (llvm-build-add builder src-off1 r-x-str0 "sv_r_o1p"))
              (new-off0  (llvm-build-add builder src-off0 off1-plus "sv_r_off0"))
              ;; Build [1 x i64] arrays
              (arr1-undef  (llvm-get-undef (llvm-array-type i64 1)))
              (res-offsets (llvm-build-insert-value builder arr1-undef new-off0  0 "sv_r_roff"))
              (res-strides (llvm-build-insert-value builder arr1-undef src-str1  0 "sv_r_rstr"))
              (res-extents (llvm-build-insert-value builder arr1-undef src-ext1  0 "sv_r_rext")))
         (let* ((r0 (llvm-build-insert-value builder result-undef src-parent   0 "sv_r_r0"))
                (r1 (llvm-build-insert-value builder r0 res-offsets 1 "sv_r_r1"))
                (r2 (llvm-build-insert-value builder r1 res-strides 2 "sv_r_r2"))
                (r3 (llvm-build-insert-value builder r2 res-extents 3 "sv_r_r3"))
                (r4 (llvm-build-insert-value builder r3 src-ext1    4 "sv_r_r4")))
           r4))))))



(defun %spirv-get-or-create-fn (module fn-name llvm-ret-type param-types param-count)
  "Gets or creates an LLVM function declaration in MODULE."
  (let ((existing (llvm-get-named-function module fn-name)))
    (if (cffi:null-pointer-p existing)
        (let ((ft (llvm-function-type llvm-ret-type param-types param-count nil)))
          (llvm-add-function module fn-name ft))
        existing)))




(defun %call-spirv-vec3-builtin (builder module spirv-name)
  "Emits a load from @__spirv_BuiltIn<SPIRV-NAME> addrspace(1) global with zeroinitializer.
   The LLVM-SPIRV translator maps addrspace(1) globals named __spirv_BuiltIn* to SPIR-V
   OpVariable BuiltIn decorations.  Using a zeroinitializer (CommonLinkage) suppresses the
   import linkage that an external declaration generates, preventing the
   ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED error from Level Zero at runtime."
  (let* ((gvar-name (format nil "__spirv_BuiltIn~a" spirv-name))
         (vec3-type (crisp-type-to-llvm-type 'ulong3 module))
         (existing  (llvm-get-named-global module gvar-name))
         (gvar      (if (cffi:null-pointer-p existing)
                        (let ((g (llvm-add-global-in-addrspace module vec3-type gvar-name 1)))
                          ;; zeroinitializer → CommonLinkage (8); suppresses import linkage attr
                          (llvm-set-initializer g (llvm-const-null vec3-type))
                          g)
                        existing)))
    (llvm-build-load2 builder vec3-type gvar (string-downcase spirv-name))))

(defun %call-spirv-uint-builtin (builder module spirv-name)
  "Emits a call to @__spirv_BuiltIn<SPIRV-NAME>() returning i32 (uint)."
  (let* ((fn-name  (format nil "__spirv_BuiltIn~a" spirv-name))
         (i32-type (llvm-int32-type))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type (cffi:null-pointer) 0)))
    (llvm-build-call2 builder
                      (llvm-function-type i32-type (cffi:null-pointer) 0 nil)
                      fn (cffi:null-pointer) 0
                      (string-downcase spirv-name))))

(defun %extract-vec3-i64 (builder vec-val dim name-suffix)
  "Extracts element at DIM (0/1/2) from a <3 x i64> LLVM value."
  (llvm-build-extract-element builder vec-val
                               (llvm-const-int (llvm-int32-type) dim nil)
                               name-suffix))



(defun %gen-product-of-vec3 (builder module spirv-name result-name)
  "Computes x*y*z for the <3 x i64> builtin named SPIRV-NAME.
   Backend-aware: uses %get-builtin-vec3 for PTX dispatch."
  (let* ((vec (%get-builtin-vec3 builder module spirv-name))
         (x   (%extract-vec3-i64 builder vec 0 "x"))
         (y   (%extract-vec3-i64 builder vec 1 "y"))
         (z   (%extract-vec3-i64 builder vec 2 "z"))
         (xy  (llvm-build-mul builder x y "xy")))
    (llvm-build-mul builder xy z result-name)))

(defun %gen-flat-linear-id-from-vecs (builder lid-vec lws-vec name)
  "Synthesizes z*lws.y*lws.x + y*lws.x + x from two <3 x i64> values."
  (let* ((x    (%extract-vec3-i64 builder lid-vec 0 "lx"))
         (y    (%extract-vec3-i64 builder lid-vec 1 "ly"))
         (z    (%extract-vec3-i64 builder lid-vec 2 "lz"))
         (lwsx (%extract-vec3-i64 builder lws-vec 0 "lwsx"))
         (lwsy (%extract-vec3-i64 builder lws-vec 1 "lwsy"))
         (lwsy_lwsx (llvm-build-mul builder lwsy lwsx "lwsy_x"))
         (z_part    (llvm-build-mul builder z lwsy_lwsx "z_part"))
         (y_part    (llvm-build-mul builder y lwsx "y_part"))
         (yx        (llvm-build-add builder y_part x "yx")))
    (llvm-build-add builder z_part yx name)))



(defun %gen-local-linear-id (builder module)
  "Synthesizes get-local-linear-id: z*lws.y*lws.x + y*lws.x + x.
   Backend-aware: uses %get-builtin-vec3 for PTX dispatch."
  (let ((lid-vec (%get-builtin-vec3 builder module "LocalInvocationId"))
        (lws-vec (%get-builtin-vec3 builder module "WorkgroupSize")))
    (%gen-flat-linear-id-from-vecs builder lid-vec lws-vec "local_linear_id")))

(defun %gen-global-linear-id (builder module)
  "Synthesizes get-global-linear-id: flat_wg * lws_total + flat_lid.
   Backend-aware: uses %get-builtin-vec3 for PTX dispatch."
  (let* ((lid-vec  (%get-builtin-vec3 builder module "LocalInvocationId"))
         (lws-vec  (%get-builtin-vec3 builder module "WorkgroupSize"))
         (flat-lid (%gen-flat-linear-id-from-vecs builder lid-vec lws-vec "flat_lid"))
         (lwsx     (%extract-vec3-i64 builder lws-vec 0 "lwsx"))
         (lwsy     (%extract-vec3-i64 builder lws-vec 1 "lwsy"))
         (lwsz     (%extract-vec3-i64 builder lws-vec 2 "lwsz"))
         (lws-xy   (llvm-build-mul builder lwsx lwsy "lws_xy"))
         (lws-tot  (llvm-build-mul builder lws-xy lwsz "lws_tot"))
         (wgid-vec (%get-builtin-vec3 builder module "WorkgroupId"))
         (ng-vec   (%get-builtin-vec3 builder module "NumWorkgroups"))
         (flat-wg  (%gen-flat-linear-id-from-vecs builder wgid-vec ng-vec "flat_wg"))
         (base     (llvm-build-mul builder flat-wg lws-tot "base")))
    (llvm-build-add builder base flat-lid "global_linear_id")))

(defun %gen-spirv-warp-barrier (builder module)
  "Emits @__spirv_ControlBarrier(i32 3, i32 3, i32 264).
   Scope=Subgroup(3) MemScope=Subgroup(3) Semantics=AcquireRelease(8)|WorkgroupMemory(256).
   BUG 210: the declaration is convergent (%mark-function-convergent)."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_ControlBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 3)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 2) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 3 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (progn
                           (log:debug "BUG 210: declaring ~a convergent" fn-name)
                           (%mark-function-convergent (llvm-add-function module fn-name fn-type) module))
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 3)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type 3 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1) (llvm-const-int i32-type 3 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 2) (llvm-const-int i32-type 264 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 3 "")
    (cffi:foreign-free args)
    (cffi:foreign-free param-types)
    (values nil nil)))

(defun %gen-spirv-control-barrier (builder module)
  "Emits @__spirv_ControlBarrier(i32 2, i32 2, i32 264).
   Scope=Workgroup(2) MemScope=Workgroup(2) Semantics=AcquireRelease(8)|WorkgroupMemory(256).
   BUG 210: the declaration is convergent (%mark-function-convergent)."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_ControlBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 3)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 2) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 3 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (progn
                           (log:debug "BUG 210: declaring ~a convergent" fn-name)
                           (%mark-function-convergent (llvm-add-function module fn-name fn-type) module))
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 3)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type 2 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1) (llvm-const-int i32-type 2 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 2) (llvm-const-int i32-type 264 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 3 "")
    (values nil nil)))

(defun %gen-spirv-memory-barrier (builder module)
  "Emits @__spirv_MemoryBarrier(i32 1, i32 520).
   MemScope=CrossWorkgroup(1) Semantics=AcquireRelease(8)|CrossWorkgroupMemory(512)."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_MemoryBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 2 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (llvm-add-function module fn-name fn-type)
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 2)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type 1 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1) (llvm-const-int i32-type 520 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 2 "")
    (values nil nil)))

;;; ----- generate-node-ir for semantic-gpu-builtin -----

;; L0-safe scalar SPIR-V builtin: load from an addrspace(1) i32 global
;; @__spirv_BuiltIn<NAME> with zeroinitializer.  Mirrors the vec3 helper
;; (%call-spirv-vec3-builtin) so the LLVM-SPIRV translator emits a
;; SPIR-V OpVariable BuiltIn decoration rather than an import-linkage
;; function declaration (which causes ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED
;; on Level Zero).
(defun %call-spirv-uint-global-builtin (builder module spirv-name)
  "Loads from an addrspace(1) i32 global @__spirv_BuiltIn<SPIRV-NAME>."
  (let* ((gvar-name (format nil "__spirv_BuiltIn~a" spirv-name))
         (i32-type  (crisp.llvm-bindings::llvm-int32-type))
         (existing  (crisp.llvm-bindings::llvm-get-named-global module gvar-name))
         (gvar      (if (cffi:null-pointer-p existing)
                        (let ((g (crisp.llvm-bindings::llvm-add-global-in-addrspace module i32-type gvar-name 1)))
                          (crisp.llvm-bindings::llvm-set-initializer g (crisp.llvm-bindings::llvm-const-null i32-type))
                          g)
                        existing)))
    (crisp.llvm-bindings::llvm-build-load2 builder i32-type gvar (string-downcase spirv-name))))


;; --- PTX synthesis helpers ---

(defun %ptx-synthesize-global-id-vec3 (builder module)
  "Synthesizes GlobalInvocationId = ctaid * ntid + tid as a <3 x i64>."
  (let* ((vec3-type (crisp-type-to-llvm-type 'ulong3 module))
         (i32-type  (llvm-int32-type))
         (acc       (llvm-get-undef vec3-type)))
    (loop for dim from 0 below 3
          do (let* ((ctaid (%ptx-read-sreg-scalar builder module "ctaid" dim))
                    (ntid  (%ptx-read-sreg-scalar builder module "ntid"  dim))
                    (tid   (%ptx-read-sreg-scalar builder module "tid"   dim))
                    (prod  (llvm-build-mul builder ctaid ntid "gid_mul"))
                    (gid   (llvm-build-add builder prod tid "gid_dim")))
               (setf acc (llvm-build-insert-element
                          builder acc gid
                          (llvm-const-int i32-type dim nil)
                          (format nil "gid_vec_~d" dim)))))
    acc))

(defun %ptx-synthesize-global-size-vec3 (builder module)
  "Synthesizes GlobalSize = nctaid * ntid as a <3 x i64>."
  (let* ((vec3-type (crisp-type-to-llvm-type 'ulong3 module))
         (i32-type  (llvm-int32-type))
         (acc       (llvm-get-undef vec3-type)))
    (loop for dim from 0 below 3
          do (let* ((nctaid (%ptx-read-sreg-scalar builder module "nctaid" dim))
                    (ntid   (%ptx-read-sreg-scalar builder module "ntid"   dim))
                    (gs     (llvm-build-mul builder nctaid ntid "gs_dim")))
               (setf acc (llvm-build-insert-element
                          builder acc gs
                          (llvm-const-int i32-type dim nil)
                          (format nil "gs_vec_~d" dim)))))
    acc))

(defun %ptx-zero-vec3 (builder module)
  "Returns a <3 x i64> of all zeros (PTX has no GlobalOffset)."
  (let* ((vec3-type (crisp-type-to-llvm-type 'ulong3 module))
         (i64-type  (llvm-int64-type))
         (i32-type  (llvm-int32-type))
         (zero      (llvm-const-int i64-type 0 nil))
         (acc       (llvm-get-undef vec3-type)))
    (loop for dim from 0 below 3
          do (setf acc (llvm-build-insert-element
                        builder acc zero
                        (llvm-const-int i32-type dim nil)
                        (format nil "zero_vec_~d" dim))))
    acc))


;; --- Backend-dispatched vec3 read ---

(defun %get-builtin-vec3 (builder module spirv-name)
  "Backend-aware vec3 builtin read.  On SPV, delegates to
   %call-spirv-vec3-builtin.  On PTX, maps SPV names to NVVM
   special-register intrinsics or synthesizes the value from
   component registers."
  (if (eq *target-backend* :ptx)
      (cond
        ((string-equal spirv-name "LocalInvocationId")
         (%ptx-read-sreg-vec3 builder module "tid"))
        ((string-equal spirv-name "WorkgroupSize")
         (%ptx-read-sreg-vec3 builder module "ntid"))
        ((string-equal spirv-name "WorkgroupId")
         (%ptx-read-sreg-vec3 builder module "ctaid"))
        ((string-equal spirv-name "NumWorkgroups")
         (%ptx-read-sreg-vec3 builder module "nctaid"))
        ((string-equal spirv-name "GlobalInvocationId")
         (%ptx-synthesize-global-id-vec3 builder module))
        ((string-equal spirv-name "GlobalSize")
         (%ptx-synthesize-global-size-vec3 builder module))
        ((string-equal spirv-name "GlobalOffset")
         (%ptx-zero-vec3 builder module))
        (t
         (log:warn "PTX: no mapping for vec3 builtin '~a', falling back to SPV path" spirv-name)
         (%call-spirv-vec3-builtin builder module spirv-name)))
      (%call-spirv-vec3-builtin builder module spirv-name)))


;; --- PTX barrier and fence intrinsics ---

(defun %ptx-syncwarp (builder module)
  "Emits @llvm.nvvm.bar.warp.sync(i32) - PTX bar.warp.sync 0xFFFFFFFF."
  (let* ((i32-type (llvm-int32-type))
         (fn-name "llvm.nvvm.bar.warp.sync")
         (void-type (llvm-void-type))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        arr))
         (fn-type   (llvm-function-type void-type param-types 1 nil))
         (fn        (%spirv-get-or-create-fn module fn-name void-type param-types 1)))
    (let ((args (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 1)))
                  (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type #xFFFFFFFF nil))
                  arr)))
      (llvm-build-call2 builder fn-type fn args 1 "")
      (cffi:foreign-free args))
    (cffi:foreign-free param-types)
    (values nil nil)))

(defun %ptx-barrier (builder module)
  "Emits @llvm.nvvm.barrier0() — PTX bar.sync 0 (workgroup barrier)."
  (let* ((fn-name "llvm.nvvm.barrier0")
         (void-type (llvm-void-type))
         (fn-type   (llvm-function-type void-type (cffi:null-pointer) 0 nil))
         (fn        (%spirv-get-or-create-fn module fn-name void-type
                                             (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "")
    (values nil nil)))

(defun %ptx-membar-cta (builder module)
  "Emits @llvm.nvvm.membar.cta() — PTX membar.cta (workgroup memory fence)."
  (let* ((fn-name "llvm.nvvm.membar.cta")
         (void-type (llvm-void-type))
         (fn-type   (llvm-function-type void-type (cffi:null-pointer) 0 nil))
         (fn        (%spirv-get-or-create-fn module fn-name void-type
                                             (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "")
    (values nil nil)))

;; --- NVPTX special-register helpers --------------------------------

(defun %ptx-read-sreg-scalar (builder module sreg-base dim)
  "Reads @llvm.nvvm.read.ptx.sreg.<SREG-BASE>.<X|Y|Z> and zext-promotes
   the i32 result to i64 (Crisp's ulong contract).
   SREG-BASE: \"tid\" / \"ntid\" / \"ctaid\" / \"nctaid\".
   DIM: 0=x, 1=y, 2=z."
  (let* ((suffix (nth dim '("x" "y" "z")))
         (fn-name (format nil "llvm.nvvm.read.ptx.sreg.~A.~A" sreg-base suffix))
         (i32-type (llvm-int32-type))
         (i64-type (llvm-int64-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0))
         (i32-val  (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0
                                     (format nil "~A_~A" sreg-base suffix))))
    (llvm-build-zext builder i32-val i64-type
                     (format nil "~A_~A_i64" sreg-base suffix))))

(defun %ptx-read-sreg-vec3 (builder module sreg-base)
  "Builds a <3 x i64> vector from x/y/z reads of the NVPTX special
   register family SREG-BASE.  Mirrors the shape of %call-spirv-vec3-builtin
   so the rest of the gpu-builtin codegen can treat both backends
   uniformly."
  (let* ((vec3-type (crisp-type-to-llvm-type 'ulong3 module))
         (x (%ptx-read-sreg-scalar builder module sreg-base 0))
         (y (%ptx-read-sreg-scalar builder module sreg-base 1))
         (z (%ptx-read-sreg-scalar builder module sreg-base 2))
         (i32-type (llvm-int32-type))
         (acc0 (llvm-get-undef vec3-type))
         (acc1 (llvm-build-insert-element builder acc0 x
                 (llvm-const-int i32-type 0 nil)
                 (format nil "~A_vec_0" sreg-base)))
         (acc2 (llvm-build-insert-element builder acc1 y
                 (llvm-const-int i32-type 1 nil)
                 (format nil "~A_vec_1" sreg-base)))
         (acc3 (llvm-build-insert-element builder acc2 z
                 (llvm-const-int i32-type 2 nil)
                 (format nil "~A_vec_2" sreg-base))))
    acc3))



;; --- PTX warp helper sreg reads (return i32, matching SPV uint convention) ---

(defun %ptx-read-warp-sreg (builder module sreg-name)
  "Reads a single NVPTX warp special register (warpid, laneid) as i32.
   Unlike %ptx-read-sreg-scalar which zext's to i64, this returns i32
   to match the SPV uint convention used by warp builtins."
  (let* ((fn-name (format nil "llvm.nvvm.read.ptx.sreg.~a" sreg-name))
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 sreg-name)))

(defun %ptx-synthesize-warp-count (builder module)
  "Synthesizes warp count per block: ceil(ntid.x * ntid.y * ntid.z / 32).
   Returns i32 to match SPV uint convention."
  (let* ((i32-type (llvm-int32-type))
         ;; Read ntid.x, ntid.y, ntid.z as i32 (before zext)
         (fn-x-name "llvm.nvvm.read.ptx.sreg.ntid.x")
         (fn-y-name "llvm.nvvm.read.ptx.sreg.ntid.y")
         (fn-z-name "llvm.nvvm.read.ptx.sreg.ntid.z")
         (fn-type   (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn-x      (%spirv-get-or-create-fn module fn-x-name i32-type (cffi:null-pointer) 0))
         (fn-y      (%spirv-get-or-create-fn module fn-y-name i32-type (cffi:null-pointer) 0))
         (fn-z      (%spirv-get-or-create-fn module fn-z-name i32-type (cffi:null-pointer) 0))
         (nx        (llvm-build-call2 builder fn-type fn-x (cffi:null-pointer) 0 "ntid_x_i32"))
         (ny        (llvm-build-call2 builder fn-type fn-y (cffi:null-pointer) 0 "ntid_y_i32"))
         (nz        (llvm-build-call2 builder fn-type fn-z (cffi:null-pointer) 0 "ntid_z_i32"))
         (nxy       (llvm-build-mul builder nx ny "nxy"))
         (total     (llvm-build-mul builder nxy nz "block_size"))
         (c31       (llvm-const-int i32-type 31 nil))
         (c32       (llvm-const-int i32-type 32 nil))
         (sum       (llvm-build-add builder total c31 "block_plus_31")))
    (llvm-build-udiv builder sum c32 "warp_count")))

(defun %ptx-synthesize-warp-id (builder module)
  "Synthesizes the STABLE block-local warp index on PTX: local-linear-id / 32.  Endeavor 139
   FIX: warp-id previously read %warpid, the volatile PHYSICAL-SM warp register the PTX ISA warns
   'may change during execution ... should not be used for work scheduling'.  Warp specialization
   IS work scheduling and needs a stable per-block index — which is exactly SPV's SubgroupId.
   local-linear-id is %tid-derived and stable; /32 gives the block-local warp index.  i32 (uint)."
  (let* ((i32-type (llvm-int32-type))
         (i64-type (llvm-int64-type))
         (llid     (%gen-local-linear-id builder module))          ; i64 (ulong convention)
         (c32      (llvm-const-int i64-type 32 nil))
         (wid64    (crisp.llvm-bindings::llvm-build-udiv builder llid c32 "warp_id64")))
    (crisp.llvm-bindings::llvm-build-trunc builder wid64 i32-type "warp_id")))



;; src/codegen.lisp  (REPLACES generate-node-ir (semantic-gpu-builtin) -- 157 Phase 1)
(defmethod generate-node-ir ((node semantic-gpu-builtin) builder module var-env di-builder di-scope location-map)
  "Generates LLVM IR for a GPU built-in function call.
   Endeavor 115 Phase 2: full PTX dispatch for all builtins."
  (declare (ignore var-env di-builder di-scope location-map))
  (let* ((bname (semantic-gpu-builtin-builtin-name node))
         (dim   (semantic-gpu-builtin-dimension node)))
    (log:info "Generating GPU builtin IR: ~a dim=~a backend=~a" bname dim *target-backend*)
    (labels
        ((vec3-or-scalar (spirv-name)
           (let ((vec (%get-builtin-vec3 builder module spirv-name)))
             (if dim
                 (values (%extract-vec3-i64 builder vec dim
                                            (format nil "~a_~a" (string-downcase spirv-name) dim))
                         nil)
                 (values vec nil)))))
      (case bname
        ;; --- Primitive 3D/scalar vector builtins ---
        (:get-global-id       (vec3-or-scalar "GlobalInvocationId"))
        (:get-local-id        (vec3-or-scalar "LocalInvocationId"))
        (:get-workgroup-id    (vec3-or-scalar "WorkgroupId"))
        (:get-num-groups      (vec3-or-scalar "NumWorkgroups"))
        (:get-local-work-size (vec3-or-scalar "WorkgroupSize"))
        (:get-global-work-size (vec3-or-scalar "GlobalSize"))
        (:get-global-offset   (vec3-or-scalar "GlobalOffset"))
        ;; --- Synthesized: GlobalInvocationId + GlobalOffset ---
        (:get-global-id-abs
         (if (eq *target-backend* :ptx)
             ;; PTX has no GlobalOffset — same as get-global-id
             (vec3-or-scalar "GlobalInvocationId")
             (let* ((gid  (%call-spirv-vec3-builtin builder module "GlobalInvocationId"))
                    (goff (%call-spirv-vec3-builtin builder module "GlobalOffset")))
               (if dim
                   (let* ((gid-n  (%extract-vec3-i64 builder gid  dim "gid_n"))
                          (goff-n (%extract-vec3-i64 builder goff dim "goff_n")))
                     (values (crisp.llvm-bindings::llvm-build-add builder gid-n goff-n "gid_abs_n") nil))
                   (values (crisp.llvm-bindings::llvm-build-add builder gid goff "gid_abs") nil)))))
        ;; --- WorkDim (hidden kernel parameter, uint) ---
        (:get-work-dim
         (values (%call-spirv-uint-builtin builder module "WorkDim") nil))
        ;; --- Synthesized scalar builtins ---
        (:get-local-linear-id
         (values (%gen-local-linear-id builder module) nil))
        (:get-local-linear-size
         (values (%gen-product-of-vec3 builder module "WorkgroupSize" "local_linear_size") nil))
        (:get-global-linear-id
         (values (%gen-global-linear-id builder module) nil))
        ((:get-global-linear-size :get-total-threads)
         (values (%gen-product-of-vec3 builder module "GlobalSize" "total_threads") nil))
        (:get-total-groups
         (values (%gen-product-of-vec3 builder module "NumWorkgroups" "total_groups") nil))
        ;; --- 110: warp helpers ---
        (:warp-id
         (if (eq *target-backend* :ptx)
             ;; Endeavor 139: synthesize local-linear-id/32 (stable), NOT %warpid (volatile).
             (values (%ptx-synthesize-warp-id builder module) nil)
             (values (%call-spirv-uint-global-builtin builder module "SubgroupId") nil)))
        (:warp-lane
         (if (eq *target-backend* :ptx)
             (values (%ptx-read-warp-sreg builder module "laneid") nil)
             (values (%call-spirv-uint-global-builtin builder module "SubgroupLocalInvocationId") nil)))
        (:warp-count
         (if (eq *target-backend* :ptx)
             (values (%ptx-synthesize-warp-count builder module) nil)
             (values (%call-spirv-uint-global-builtin builder module "NumSubgroups") nil)))
        ;; --- Barriers (void) ---
        ;; Endeavor 152: a cluster-wide rendezvous.  On PTX this is exactly the fence Crisp
        ;; already emits for cluster entry/exit (%gen-nvvm-cluster-barrier), so the lowering is
        ;; one that has run on hardware in every clustered kernel, not a new one.
        ;;
        ;; EVERYWHERE ELSE IT DEGRADES TO sync-workgroup, and that degrade is EXACT rather than
        ;; approximate: a cluster of one workgroup IS a workgroup, and NVIDIA's own
        ;; cluster_group::sync() is barrier_arrive + barrier_wait with no __syncthreads(), so a
        ;; cluster barrier already covers intra-workgroup convergence.  Verified in Phase 0.
        (:sync-cluster
         (if (and (eq *target-backend* :ptx)
                  (%arch-supports-clusters-p (or *ir-target-arch* :sm_80)))
             (%gen-nvvm-cluster-barrier builder)
             (if (eq *target-backend* :ptx)
                 (%ptx-barrier builder module)
                 (%gen-spirv-control-barrier builder module))))
        (:sync-workgroup
         (if (eq *target-backend* :ptx)
             (%ptx-barrier builder module)
             (%gen-spirv-control-barrier builder module)))
        ;; 157: the two halves of a split workgroup barrier.  PTX is REFUSED rather than
        ;; approximated -- NVIDIA's bar.arrive / bar.sync are not the same rendezvous, and a silent
        ;; mis-mapping of a barrier deadlocks a GPU instead of producing a wrong number.
        (:sync-workgroup-arrive
         (if (eq *target-backend* :ptx)
             (error 'crisp-compiler-error
               :message "(sync-workgroup :arrive) is SPIR-V only.  The PTX backend has no equivalent rendezvous -- bar.arrive does not carry the same semantics -- so Crisp refuses rather than emitting a barrier that means something else.  Use the fused (sync-workgroup) on this backend."
               :source-location nil)
             (%gen-spirv-split-barrier builder module :arrive)))
        (:sync-workgroup-wait
         (if (eq *target-backend* :ptx)
             (error 'crisp-compiler-error
               :message "(sync-workgroup :wait) is SPIR-V only.  The PTX backend has no equivalent rendezvous -- bar.sync does not carry the same semantics -- so Crisp refuses rather than emitting a barrier that means something else.  Use the fused (sync-workgroup) on this backend."
               :source-location nil)
             (%gen-spirv-split-barrier builder module :wait)))
        (:sync-warp
         (if (eq *target-backend* :ptx)
             (%ptx-syncwarp builder module)
             (%gen-spirv-warp-barrier builder module)))
        (:mem-fence
         (if (eq *target-backend* :ptx)
             (%ptx-membar-gl builder module)
             (%gen-spirv-memory-barrier builder module)))
        ;; 175: the cheap fence.  membar.cta / Workgroup scope -- %ptx-membar-cta was left in place
        ;; by the 088 fix for exactly this caller.
        (:mem-fence-workgroup
         (if (eq *target-backend* :ptx)
             (%ptx-membar-cta builder module)
             (%gen-spirv-memory-barrier-workgroup builder module)))
        ;; The local is BNAME; `builtin-name` was a stale name carried over from the
        ;; commented-out copy of this method above, and would have signalled
        ;; unbound-variable instead of naming the offending builtin.
        (t (error "Unknown GPU builtin ~a" bname))))))

(defun %194-workgroup-slot (module llvm-type)
  "Endeavour 194 (F7): a fresh workgroup-memory (addrspace 3) global of LLVM-TYPE for one
   to-workgroup-uniform site -- `.shared` on PTX, a Workgroup OpVariable on SPIR-V.  Internal and undef:
   workgroup memory has no initializer on either target, and the slot is always written before it is read."
  (let ((name (loop for i from 0
                    for n = (format nil "__crisp_wgu_~d" i)
                    when (cffi:null-pointer-p (crisp.llvm-bindings::llvm-get-named-global module n))
                      return n)))
    (let ((g (crisp.llvm-bindings::llvm-add-global-in-addrspace module llvm-type name 3)))
      (crisp.llvm-bindings::llvm-set-linkage g 8) ; LLVMInternalLinkage
      (crisp.llvm-bindings::llvm-set-initializer g (crisp.llvm-bindings::llvm-get-undef llvm-type))
      (crisp.llvm-bindings::llvm-set-alignment g 16)
      (log:debug "194: workgroup broadcast slot ~a" name)
      g)))

(defun %194-workgroup-barrier (builder module)
  "Endeavour 194: a workgroup barrier on the current target."
  (if (eq *target-backend* :ptx)
      (%ptx-barrier builder module)
      (%gen-spirv-control-barrier builder module)))

(defmethod generate-node-ir ((node semantic-to-workgroup-uniform) builder module var-env di-builder di-scope location-map)
  "Emits IR to make a value uniform across the workgroup.
   Endeavour 194 (F7) -- the broadcast ideal_001 specifies (it used to be a barrier and a pass-through,
   which left a per-thread value labelled uniform):
     barrier                  -- a previous pass through this site (a loop) has finished reading the slot
     if local id == 0: slot <- X
     barrier                  -- the store is visible
     every thread: X <- slot
   Two barriers always: the cost the doc warns of.  (declare (uniform x)) is the free assertion."
  (let* ((val-node (semantic-to-workgroup-uniform-value-node node))
         (val (generate-node-ir val-node builder module var-env di-builder di-scope location-map))
         (llvm-ty (crisp.llvm-bindings::llvm-type-of val))
         (slot (%194-workgroup-slot module llvm-ty))
         (lid (generate-node-ir (make-semantic-gpu-builtin :builtin-name :get-local-linear-id
                                                           :dimension nil :type 'ulong)
                                builder module var-env di-builder di-scope location-map))
         (is0 (crisp.llvm-bindings::llvm-build-icmp
               builder +llvm-int-eq+ lid
               (crisp.llvm-bindings::llvm-const-int (crisp.llvm-bindings::llvm-type-of lid) 0 nil)
               "wgu_is0"))
         (fn (crisp.llvm-bindings::llvm-get-basic-block-parent
              (crisp.llvm-bindings::llvm-get-insert-block builder)))
         (bb-store (crisp.llvm-bindings::llvm-append-basic-block fn "wgu_store"))
         (bb-join (crisp.llvm-bindings::llvm-append-basic-block fn "wgu_join")))
    (%194-workgroup-barrier builder module)
    (crisp.llvm-bindings::llvm-build-cond-br builder is0 bb-store bb-join)
    (crisp.llvm-bindings::llvm-position-builder-at-end builder bb-store)
    (crisp.llvm-bindings::llvm-build-store builder val slot)
    (crisp.llvm-bindings::llvm-build-br builder bb-join)
    (crisp.llvm-bindings::llvm-position-builder-at-end builder bb-join)
    (%194-workgroup-barrier builder module)
    (values (crisp.llvm-bindings::llvm-build-load2 builder llvm-ty slot "wgu_val") nil)))

(defmethod generate-node-ir ((node semantic-to-warp-uniform) builder module var-env di-builder di-scope location-map)
  "Emits IR to make a value uniform across the warp.
   Endeavour 194 (F7) -- the broadcast ideal_001 specifies (it used to be a __syncwarp and a
   pass-through): every lane takes LANE 0's value with a full-width index shuffle.  Floats ride the
   integer path by bitcast and 64-bit values are split, exactly as a user shuffle (173 D9).  The
   analyser admits only *shuffle-value-types*."
  (let* ((ty (resolve-type-alias (semantic-to-warp-uniform-type node)))
         (val (generate-node-ir (semantic-to-warp-uniform-value-node node)
                                builder module var-env di-builder di-scope location-map))
         (i32 (crisp.llvm-bindings::llvm-int32-type))
         (i64 (crisp.llvm-bindings::llvm-int64-type))
         (lane0 (crisp.llvm-bindings::llvm-const-int i32 0 nil))
         (width (%173-warp-size)))
    (log:debug "194 codegen to-warp-uniform: ty=~a width=~a backend=~a" ty width *target-backend*)
    (values
     (ecase ty
       ((int uint)
        (%shuffle-emit-i32 builder module :idx val lane0 width))
       ((float)
        (let* ((bits (crisp.llvm-bindings::llvm-build-bit-cast builder val i32 "wu_fbits"))
               (res (%shuffle-emit-i32 builder module :idx bits lane0 width)))
          (crisp.llvm-bindings::llvm-build-bit-cast builder res (resolve-type-to-llvm 'float) "wu_fval")))
       ((long ulong)
        (%shuffle-emit-i64 builder module :idx val lane0 width))
       ((double)
        (let* ((bits (crisp.llvm-bindings::llvm-build-bit-cast builder val i64 "wu_dbits"))
               (res (%shuffle-emit-i64 builder module :idx bits lane0 width)))
          (crisp.llvm-bindings::llvm-build-bit-cast builder res (resolve-type-to-llvm 'double) "wu_dval"))))
     nil)))



;;; Endeavour 180 -- loop unrolling: the !llvm.loop node on a counted loop's latch, and the
;;; per-target stream default.  tests/spec/180-loop-unroll/loop-unroll.md

(defparameter *stream-unroll-max-factor* 8
  "Endeavour 180.  The largest factor the stream default picks.  Probe 1 measured up to x8; a
   1-byte element would otherwise ask for x16, which no probe has run.")

(defun %effective-loop-unroll (spec)
  "Endeavour 180.  What the codegen emits for a loop's unroll SPEC on the current *target-backend*:
   (values :count N), (values :full), (values :disable), or NIL for no metadata.  An explicit
   request is emitted as written on every target; the stream default, (:stream BYTES), is a factor
   only where the active hardware profile's :stream-bytes-in-flight gives a budget (182; 180 kept it in
   a per-target constant) and the factor is above 1."
  (case (first spec)
    (:count (values :count (second spec)))
    (:full (values :full))
    (:disable (values :disable))
    (:stream
     (let* ((budget (getf (active-hardware-profile) :stream-bytes-in-flight))
            (bytes (second spec))
            (n (and budget bytes (plusp bytes)
                    (min *stream-unroll-max-factor* (max 1 (floor budget bytes))))))
       (log:debug "180: stream default on ~s, ~a-byte elements, budget ~a -> x~a"
                  *target-backend* bytes budget n)
       (when (and n (> n 1)) (values :count n))))
    (t nil)))

(defun %attach-loop-unroll-metadata (latch-br module spec)
  "Endeavour 180.  Attaches !llvm.loop to LATCH-BR, a loop's back-edge branch, for the unroll SPEC
   (see %effective-loop-unroll).  The loop ID is LLVM's distinct, self-referential node:
     !L = distinct !{!L, !P}     !P = !{!\"llvm.loop.unroll.count\", i32 N}   (or .full / .disable)
   LLVM-C cannot create a distinct node directly, so operand 0 starts as a temporary placeholder
   that is then replaced with the node itself -- which LLVM turns into a distinct node.  Returns
   LATCH-BR."
  (multiple-value-bind (kind n) (%effective-loop-unroll spec)
    (when kind
      (let* ((ctx (crisp.llvm-bindings::llvm-get-module-context module))
             (prop-name (ecase kind
                          (:count "llvm.loop.unroll.count")
                          (:full "llvm.loop.unroll.full")
                          (:disable "llvm.loop.unroll.disable")))
             (prop (cffi:with-foreign-object (ops :pointer 2)
                     (setf (cffi:mem-aref ops :pointer 0)
                           (crisp.llvm-bindings::llvm-md-string-in-context2 ctx prop-name (length prop-name)))
                     (when (eq kind :count)
                       (setf (cffi:mem-aref ops :pointer 1)
                             (crisp.llvm-bindings::llvm-value-as-metadata
                              (crisp.llvm-bindings::llvm-const-int (crisp.llvm-bindings::llvm-int32-type) n nil))))
                     (crisp.llvm-bindings::llvm-md-node-in-context2 ctx ops (if (eq kind :count) 2 1))))
             (temp (crisp.llvm-bindings::llvm-temporary-md-node ctx (cffi:null-pointer) 0))
             (loop-id (cffi:with-foreign-object (ops :pointer 2)
                        (setf (cffi:mem-aref ops :pointer 0) temp
                              (cffi:mem-aref ops :pointer 1) prop)
                        (crisp.llvm-bindings::llvm-md-node-in-context2 ctx ops 2)))
             (kind-id (crisp.llvm-bindings::llvm-get-md-kind-id-in-context ctx "llvm.loop" 9)))
        (crisp.llvm-bindings::llvm-metadata-replace-all-uses-with temp loop-id)
        (crisp.llvm-bindings::llvm-set-metadata
         latch-br kind-id (crisp.llvm-bindings::llvm-metadata-as-value ctx loop-id))
        (log:debug "180: !llvm.loop ~a~@[ ~a~] on a latch (~s)" prop-name n *target-backend*))))
  latch-br)

(defmethod generate-node-ir ((node semantic-dotimes) builder module var-env di-builder di-scope location-map)
  "Generates IR for (dotimes (var limit [stride]) body...).
   Uses alloca+branch loop pattern (consistent with semantic-if).
   LLVM mem2reg promotes the alloca to a phi node during optimization.
   Endeavour 180: the back-edge branch carries !llvm.loop when the loop has an unroll request
   (%attach-loop-unroll-metadata)."
  (let* ((limit-node  (semantic-dotimes-limit-node node))
         (stride-node (semantic-dotimes-stride-node node))
         (var-name    (semantic-dotimes-var-name node))
         (body        (semantic-dotimes-body node))
         ;; Determine LLVM type and signed/unsigned comparison from limit type
         (limit-type  (get-single-value-type limit-node))
         (limit-ct    (gethash limit-type *crisp-types*))
         (is-unsigned (and limit-ct (eq (crisp-type-category limit-ct) :unsigned-int)))
         (cmp-pred    (if is-unsigned +llvm-int-ult+ +llvm-int-slt+))
         (llvm-type   (crisp-type-to-llvm-type limit-type module))
         ;; Current function
         (current-fn  (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         ;; Generate limit value in current block
         (limit-val   (generate-node-ir limit-node builder module var-env di-builder di-scope location-map))
         ;; Generate stride value (or constant 1)
         (stride-val  (if stride-node
                          (generate-node-ir stride-node builder module var-env di-builder di-scope location-map)
                          (llvm-const-int llvm-type 1 0)))
         ;; Endeavour 172 -- BUG: (dotimes (i n 0) ...) never terminated.  A stride that cannot
         ;; advance the loop variable runs ZERO iterations rather than spinning forever.  Folds
         ;; away for the constant strides that every existing dotimes has.
         (stride-ok   (llvm-build-icmp builder (if is-unsigned +llvm-int-ne+ +llvm-int-sgt+)
                                       stride-val (llvm-const-int llvm-type 0 0) "dt_stride_ok"))
         ;; Alloca for the loop variable; initialize to 0
         (i-alloca    (llvm-build-alloca builder llvm-type (string-downcase (symbol-name var-name))))
         (_           (llvm-build-store builder (llvm-const-int llvm-type 0 0) i-alloca))
         ;; Basic blocks
         (check-block (llvm-append-basic-block current-fn "dt_check"))
         (body-block  (llvm-append-basic-block current-fn "dt_body"))
         (exit-block  (llvm-append-basic-block current-fn "dt_exit")))
    (declare (ignore _))
    ;; Branch from current block into loop check -- but only if the stride can advance it
    (llvm-build-cond-br builder stride-ok check-block exit-block)
    ;; --- Check Block: if i < limit goto body else goto exit ---
    (llvm-position-builder-at-end builder check-block)
    (let* ((i-val   (llvm-build-load2 builder llvm-type i-alloca "i"))
           (cond-v  (llvm-build-icmp builder cmp-pred i-val limit-val "dt_cond")))
      (llvm-build-cond-br builder cond-v body-block exit-block))
    ;; --- Body Block ---
    (llvm-position-builder-at-end builder body-block)
    (let ((body-env (alexandria:copy-hash-table var-env)))
      ;; Expose the loop variable via the alloca so var-read loads from it
      (setf (gethash var-name body-env) i-alloca)
      ;; Generate body expressions
      (dolist (body-node body)
        (generate-node-ir body-node builder module body-env di-builder di-scope location-map))
      ;; Increment: i += stride
      (let* ((i-cur  (llvm-build-load2 builder llvm-type i-alloca "i_cur"))
             (i-next (llvm-build-add builder i-cur stride-val "i_next")))
        (llvm-build-store builder i-next i-alloca)))
    ;; Branch back to check (unless body already terminated, e.g. explicit return)
    ;; Endeavour 180: the back-edge is the loop's latch -- it carries the unroll request, if any.
    (unless (terminator-p (llvm-get-insert-block builder))
      (%attach-loop-unroll-metadata (llvm-build-br builder check-block) module
                                    (semantic-dotimes-unroll node)))
    ;; --- Exit Block ---
    (llvm-position-builder-at-end builder exit-block)
    ;; dotimes returns void
    (values nil nil)))

;;; ---------------------------------------------------------------------------
;;; Endeavour 172 -- the dotimes family: dec-times, dec-times-by-half / -by-factor,
;;; do-times-by-doubling / -by-multiply, do-power-step, dec-power-step, each with a +
;;; variant.  Decisions D1-D7: tests/spec/172-do-times-variants/do-times-variants.md
;;; ---------------------------------------------------------------------------
(defun %loop-variant-coerce (builder value llvm-type)
  "Zero-extends or truncates the unsigned integer VALUE to LLVM-TYPE (the loop variable's type)."
  (let ((from (crisp.llvm-bindings::llvm-get-int-type-width (llvm-type-of value)))
        (to (crisp.llvm-bindings::llvm-get-int-type-width llvm-type)))
    (cond ((= from to) value)
          ((< from to) (llvm-build-zext builder value llvm-type "lv_zext"))
          (t (llvm-build-trunc builder value llvm-type "lv_trunc")))))

(defmethod generate-node-ir ((node semantic-loop-variant) builder module var-env di-builder di-scope location-map)
  "Generates a dotimes-variant loop (endeavour 172) as a GUARDED, BOTTOM-TESTED loop:
     entry:  operands; GUARD -> pre | exit      (runtime D3 gates: bad operands = zero trips)
     pre:    start value, loop invariants; -> body   (divisions happen only past the guard)
     body:   BODY; next = step(i); cont = test(i) -> body | exit
   Every step is overflow-safe, so termination does not depend on the operand values:
     :dec-times      guard N/=0, s/=0   start ((N-1)/s)*s      cont i >= s       next i - s
     :dec-by-factor  guard N/=0, f>1    start N                cont next /= 0    next i / f
     :multiply       guard init/=0, f>1, init<=N; lim = N/f;   cont i <= lim     next i * f
     :power-up       guard N>1          start 1, lim=(N-1)/2   cont i <= lim     next i * 2
     :power-down     guard N>1          start 2^(W-1-clz(N-1)) cont next /= 0    next i / 2
   The loop variable lives in an alloca (mem2reg promotes it), as in dotimes.
   Endeavour 180: the latch branch carries !llvm.loop when the loop has an unroll request."
  (let* ((kind (semantic-loop-variant-kind node))
         (var-name (semantic-loop-variant-var-name node))
         (llvm-type (crisp-type-to-llvm-type (semantic-loop-variant-var-type node) module))
         (width (crisp.llvm-bindings::llvm-get-int-type-width llvm-type))
         (current-fn (llvm-get-basic-block-parent (llvm-get-insert-block builder))))
    (flet ((gen (n) (when n
                      (%loop-variant-coerce
                       builder
                       (generate-node-ir n builder module var-env di-builder di-scope location-map)
                       llvm-type)))
           (k (v) (llvm-const-int llvm-type v 0))
           (cmp (pred a b) (llvm-build-icmp builder pred a b "lv_cmp"))
           (all (&rest cs) (reduce (lambda (a b) (crisp.llvm-bindings::llvm-build-and builder a b "lv_guard")) cs)))
      (let* ((n-val (gen (semantic-loop-variant-limit-node node)))
             (s-val (or (gen (semantic-loop-variant-stride-node node)) (k 1)))
             (init-val (or (gen (semantic-loop-variant-init-node node)) (k 1)))
             (f-val (or (gen (semantic-loop-variant-factor-node node)) (k 2)))
             (guard (ecase kind
                      (:dec-times (all (cmp +llvm-int-ne+ n-val (k 0)) (cmp +llvm-int-ne+ s-val (k 0))))
                      (:dec-by-factor (all (cmp +llvm-int-ne+ n-val (k 0)) (cmp +llvm-int-ugt+ f-val (k 1))))
                      (:multiply (all (cmp +llvm-int-ne+ init-val (k 0)) (cmp +llvm-int-ugt+ f-val (k 1))
                                      (cmp +llvm-int-ule+ init-val n-val)))
                      ((:power-up :power-down) (cmp +llvm-int-ugt+ n-val (k 1)))))
             (i-alloca (llvm-build-alloca builder llvm-type (string-downcase (symbol-name var-name))))
             (pre-block (llvm-append-basic-block current-fn "lv_pre"))
             (body-block (llvm-append-basic-block current-fn "lv_body"))
             (exit-block (llvm-append-basic-block current-fn "lv_exit"))
             (lim nil))
        (log:debug "loop-variant codegen: ~s var ~a i~d" kind var-name width)
        (llvm-build-cond-br builder guard pre-block exit-block)
        ;; --- pre: start value + loop invariants (divisions are safe past the guard) ---
        (llvm-position-builder-at-end builder pre-block)
        (let ((start
                (ecase kind
                  (:dec-times
                   (llvm-build-mul builder
                                   (llvm-build-udiv builder (llvm-build-sub builder n-val (k 1) "lv_nm1")
                                                    s-val "lv_q")
                                   s-val "lv_start"))
                  (:dec-by-factor n-val)
                  (:multiply
                   (setf lim (llvm-build-udiv builder n-val f-val "lv_lim"))
                   init-val)
                  (:power-up
                   (setf lim (crisp.llvm-bindings::llvm-build-l-shr builder (llvm-build-sub builder n-val (k 1) "lv_nm1")
                                               (k 1) "lv_lim"))
                   (k 1))
                  (:power-down
                   (let* ((nm1 (llvm-build-sub builder n-val (k 1) "lv_nm1"))
                          (clz (%hw-call builder module (format nil "llvm.ctlz.i~d" width) llvm-type
                                         (list nm1 (llvm-const-int (llvm-int1-type) 0 0)) "lv_clz"))
                          (sh (llvm-build-sub builder (k (1- width)) clz "lv_sh")))
                     (crisp.llvm-bindings::llvm-build-shl builder (k 1) sh "lv_start"))))))
          (llvm-build-store builder start i-alloca))
        (llvm-build-br builder body-block)
        ;; --- body ---
        (llvm-position-builder-at-end builder body-block)
        (let ((body-env (alexandria:copy-hash-table var-env)))
          (setf (gethash var-name body-env) i-alloca)
          (dolist (body-node (semantic-loop-variant-body node))
            (generate-node-ir body-node builder module body-env di-builder di-scope location-map)))
        ;; --- latch: step + continue test, overflow-safe ---
        (unless (terminator-p (llvm-get-insert-block builder))
          (let* ((i-cur (llvm-build-load2 builder llvm-type i-alloca "i_cur"))
                 (next nil)
                 (cont nil))
            (ecase kind
              (:dec-times
               (setf next (llvm-build-sub builder i-cur s-val "i_next")
                     cont (cmp +llvm-int-uge+ i-cur s-val)))
              ((:dec-by-factor :power-down)
               (setf next (if (eq kind :power-down)
                              (crisp.llvm-bindings::llvm-build-l-shr builder i-cur (k 1) "i_next")
                              (llvm-build-udiv builder i-cur f-val "i_next"))
                     cont (cmp +llvm-int-ne+ next (k 0))))
              ((:multiply :power-up)
               (setf next (if (eq kind :power-up)
                              (crisp.llvm-bindings::llvm-build-shl builder i-cur (k 1) "i_next")
                              (llvm-build-mul builder i-cur f-val "i_next"))
                     cont (cmp +llvm-int-ule+ i-cur lim))))
            (llvm-build-store builder next i-alloca)
            ;; Endeavour 180: the bottom test is the latch -- it carries the unroll request, if any.
            (%attach-loop-unroll-metadata (llvm-build-cond-br builder cont body-block exit-block)
                                          module (semantic-loop-variant-unroll node))))
        (llvm-position-builder-at-end builder exit-block)
        (values nil nil)))))

;;; Endeavour 184 -- (return-from-loop).
(defvar *loop-exit-targets* nil
  "Endeavour 184: a stack of one-element boxes, one per dotimes-family loop being generated, innermost
   first.  The first (return-from-loop) in a loop creates that loop's early-exit block and stores it
   in the box; the loop's :around method then branches that block to the loop's exit.")

(defun %184-call-with-loop-exit-target (builder thunk)
  "Endeavour 184: generates a dotimes-family loop by calling THUNK with a fresh box pushed on
   *loop-exit-targets*.  If the body used (return-from-loop), the box holds the early-exit block;
   once the loop is generated -- the builder then sits at the loop's exit block -- that block is
   branched to the exit.  Returns THUNK's values."
  (let* ((box (list nil))
         (*loop-exit-targets* (cons box *loop-exit-targets*)))
    (multiple-value-prog1 (funcall thunk)
      (let ((early (car box)))
        (when early
          (let ((exit (llvm-get-insert-block builder)))
            (log:debug "184: loop has an early exit; joining it to the loop exit")
            (llvm-position-builder-at-end builder early)
            (llvm-build-br builder exit)
            (llvm-position-builder-at-end builder exit)))))))

(defmethod generate-node-ir :around ((node semantic-dotimes) builder module var-env
                                     di-builder di-scope location-map)
  "Endeavour 184: gives (return-from-loop) in this loop's body a target.  See
   %184-call-with-loop-exit-target."
  (declare (ignore module var-env di-builder di-scope location-map))
  (%184-call-with-loop-exit-target builder (lambda () (call-next-method))))

(defmethod generate-node-ir :around ((node semantic-loop-variant) builder module var-env
                                     di-builder di-scope location-map)
  "Endeavour 184: gives (return-from-loop) in this loop's body a target.  See
   %184-call-with-loop-exit-target."
  (declare (ignore module var-env di-builder di-scope location-map))
  (%184-call-with-loop-exit-target builder (lambda () (call-next-method))))

(defmethod generate-node-ir ((node semantic-return-from-loop) builder module var-env
                             di-builder di-scope location-map)
  "Generates (return-from-loop): an unconditional branch to the innermost loop's early-exit block
   (created on first use), then a fresh block with no predecessors for whatever the body emits after
   it -- so every later `terminator-p` check in the loop codegen still sees an open block, and the
   dead code is removed by the optimiser.  Endeavour 184."
  (declare (ignore module var-env di-builder di-scope location-map))
  (let ((box (first *loop-exit-targets*)))
    (unless box
      (error "Compiler error: return-from-loop reached codegen outside any loop (the analyser should have refused it)."))
    (let ((fn (llvm-get-basic-block-parent (llvm-get-insert-block builder))))
      (unless (car box)
        (setf (car box) (llvm-append-basic-block fn "loop_early_exit")))
      (llvm-build-br builder (car box))
      (llvm-position-builder-at-end builder (llvm-append-basic-block fn "after_return_from_loop"))
      (values nil nil))))

(defmethod generate-node-ir ((node semantic-while) builder module var-env di-builder di-scope location-map)
  "Generates IR for (while condition body...)."
  (let* ((condition-node (semantic-while-condition-node node))
         (body           (semantic-while-body node))
         (current-fn     (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (check-block    (llvm-append-basic-block current-fn "wh_check"))
         (body-block     (llvm-append-basic-block current-fn "wh_body"))
         (exit-block     (llvm-append-basic-block current-fn "wh_exit")))
    
    (llvm-build-br builder check-block)
    ;; --- Check Block ---
    (llvm-position-builder-at-end builder check-block)
    (let* ((cond-val (generate-node-ir condition-node builder module var-env di-builder di-scope location-map))
           (cond-bool (llvm-build-icmp builder +llvm-int-ne+ cond-val (llvm-const-int (llvm-int32-type) 0 nil) "wh_cond")))
      (llvm-build-cond-br builder cond-bool body-block exit-block))
    
    ;; --- Body Block ---
    (llvm-position-builder-at-end builder body-block)
    (dolist (body-node body)
      (generate-node-ir body-node builder module var-env di-builder di-scope location-map))
    (unless (terminator-p (llvm-get-insert-block builder))
      (llvm-build-br builder check-block))
      
    ;; --- Exit Block ---
    (llvm-position-builder-at-end builder exit-block)
    (values nil nil)))

(defmethod generate-node-ir ((node semantic-eq) builder module var-env di-builder di-scope location-map)
  "Generates IR for =, guarding against NIL lhs-type for enum/keyword operands."
  (multiple-value-bind (lhs lhs-loc)
      (generate-node-ir (semantic-eq-left-arg node) builder module var-env di-builder di-scope location-map)
    (declare (ignore lhs-loc))
    (multiple-value-bind (rhs rhs-loc)
        (generate-node-ir (semantic-eq-right-arg node) builder module var-env di-builder di-scope location-map)
      (declare (ignore rhs-loc))
      (let* ((lhs-type-name (get-single-value-type (semantic-eq-left-arg node)))
             (lhs-type (gethash lhs-type-name *crisp-types*))
             (lhs (extract-primary-value builder lhs (semantic-node-type (semantic-eq-left-arg node))))
             (rhs (extract-primary-value builder rhs (semantic-node-type (semantic-eq-right-arg node))))
             ;; Guard: enums and keywords are NOT in *crisp-types*; they compile to i32 → signed int.
             (is-float    (and lhs-type (eq (crisp-type-category lhs-type) :float)))
             (cmp-inst
              (if is-float
                  (llvm-build-fcmp builder +llvm-real-oeq+ lhs rhs "fcmp_tmp")
                  (llvm-build-icmp builder +llvm-int-eq+ lhs rhs "icmp_tmp"))))
        (values (llvm-build-zext builder cmp-inst (llvm-int32-type) "bool_ext") nil)))))






(defun %gen-nvvm-cp-async-elem (builder module dst-ptr src-ptr elem-bytes)
  "Emits @llvm.nvvm.cp.async.ca.shared.global.{4|8|16}(dst, src).
   ELEM-BYTES picks the right intrinsic variant."
  (let* ((fn-name (case elem-bytes
                    (4  "llvm.nvvm.cp.async.ca.shared.global.4")
                    (8  "llvm.nvvm.cp.async.ca.shared.global.8")
                    (16 "llvm.nvvm.cp.async.ca.shared.global.16")
                    (t (error "%gen-nvvm-cp-async-elem: unsupported elem-bytes ~A (need 4, 8, or 16)"
                              elem-bytes))))
         (i8-type    (llvm-int8-type))
         (ptr-as3    (llvm-pointer-type i8-type 3))
         (ptr-as1    (llvm-pointer-type i8-type 1))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) ptr-as3)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) ptr-as1)
                        arr))
         (fn-type    (llvm-function-type (llvm-void-type) param-types 2 nil))
         (fn         (%spirv-get-or-create-fn module fn-name (llvm-void-type) param-types 2))
         (args       (cffi:foreign-alloc 'llvm-value-ref :count 2)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) dst-ptr)
    (setf (cffi:mem-aref args 'llvm-value-ref 1) src-ptr)
    (llvm-build-call2 builder fn-type fn args 2 "")))

(defun %gen-nvvm-cp-async-commit-group (builder module)
  "Emits @llvm.nvvm.cp.async.commit.group() — closes the current async-copy group
   (the canonical Ampere cp.async idiom; no mbarrier object required)."
  (let* ((fn-name  "llvm.nvvm.cp.async.commit.group")
         (fn-type  (llvm-function-type (llvm-void-type) (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name (llvm-void-type)
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "")))

(defun %gen-nvvm-cp-async-wait-group (builder module n)
  "Emits @llvm.nvvm.cp.async.wait.group(i32 N) — blocks until all but the N most
   recent async-copy groups have completed.  N=0 waits for every committed group."
  (let* ((fn-name    "llvm.nvvm.cp.async.wait.group")
         (i32-type   (llvm-int32-type))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        arr))
         (fn-type    (llvm-function-type (llvm-void-type) param-types 1 nil))
         (fn         (%spirv-get-or-create-fn module fn-name (llvm-void-type) param-types 1))
         (args       (cffi:foreign-alloc 'llvm-value-ref :count 1)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) (llvm-const-int i32-type n nil))
    (llvm-build-call2 builder fn-type fn args 1 "")))

(defun %gen-nvvm-mbarrier-init-shared (builder module mbarrier-ptr count-val)
  "Emits @llvm.nvvm.mbarrier.init.shared(ptr addrspace(3), i32 count)."
  (let* ((fn-name    "llvm.nvvm.mbarrier.init.shared")
         (i32-type   (llvm-int32-type))
         (i8-type    (llvm-int8-type))
         (ptr-as3    (llvm-pointer-type i8-type 3))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) ptr-as3)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        arr))
         (fn-type    (llvm-function-type (llvm-void-type) param-types 2 nil))
         (fn         (%spirv-get-or-create-fn module fn-name (llvm-void-type) param-types 2))
         (args       (cffi:foreign-alloc 'llvm-value-ref :count 2)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) mbarrier-ptr)
    (setf (cffi:mem-aref args 'llvm-value-ref 1) count-val)
    (llvm-build-call2 builder fn-type fn args 2 "")))

(defun %gen-nvvm-cp-async-mbarrier-arrive-noinc-shared (builder module mbarrier-ptr)
  "Emits @llvm.nvvm.cp.async.mbarrier.arrive.noinc.shared(ptr addrspace(3))."
  (let* ((fn-name    "llvm.nvvm.cp.async.mbarrier.arrive.noinc.shared")
         (i8-type    (llvm-int8-type))
         (ptr-as3    (llvm-pointer-type i8-type 3))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) ptr-as3)
                        arr))
         (fn-type    (llvm-function-type (llvm-void-type) param-types 1 nil))
         (fn         (%spirv-get-or-create-fn module fn-name (llvm-void-type) param-types 1))
         (args       (cffi:foreign-alloc 'llvm-value-ref :count 1)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) mbarrier-ptr)
    (llvm-build-call2 builder fn-type fn args 1 "")))

(defun %gen-nvvm-mbarrier-arrive-shared (builder module mbarrier-ptr)
  "Emits @llvm.nvvm.mbarrier.arrive.shared(ptr addrspace(3)) -> i64 state."
  (let* ((fn-name    "llvm.nvvm.mbarrier.arrive.shared")
         (i64-type   (llvm-int64-type))
         (i8-type    (llvm-int8-type))
         (ptr-as3    (llvm-pointer-type i8-type 3))
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) ptr-as3)
                        arr))
         (fn-type    (llvm-function-type i64-type param-types 1 nil))
         (fn         (%spirv-get-or-create-fn module fn-name i64-type param-types 1))
         (args       (cffi:foreign-alloc 'llvm-value-ref :count 1)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) mbarrier-ptr)
    (llvm-build-call2 builder fn-type fn args 1 "mbar_state")))


;; Endeavor 137 (Chapter 1.5) — NVIDIA :block TMA.  A monotonic counter naming the per-CTA
;; SLM mbarrier globals (one per :block barrier binding).
(defvar *tma-mbar-counter* 0
  "Monotonic id source for unique __crisp_mbar_N shared globals (Endeavor 137 TMA).")

(defun %coerce-to-i32 (builder val)
  "Coerces an integer VAL to i32 for a TMA tile-box coordinate: trunc if wider, zext if
   narrower (coords are non-negative), pass-through if already i32."
  (let* ((i32   (llvm-int32-type))
         (vtype (llvm-type-of val))
         (width (crisp.llvm-bindings::llvm-get-int-type-width vtype)))
    (cond ((= width 32) val)
          ((> width 32) (llvm-build-trunc builder val i32 "coord_i32"))
          (t            (llvm-build-zext  builder val i32 "coord_i32")))))

(defun %coerce-to-i64 (builder val)
  "Coerces an integer VAL to i64 (Endeavor 138: a runtime make-view element offset, which is
   multiplied by the element size to bump the pointer): zext if narrower (offsets are
   non-negative), trunc if wider, pass-through if already i64."
  (let* ((i64   (llvm-int64-type))
         (vtype (llvm-type-of val))
         (width (crisp.llvm-bindings::llvm-get-int-type-width vtype)))
    (cond ((= width 64) val)
          ((> width 64) (llvm-build-trunc builder val i64 "off_i64"))
          (t            (llvm-build-zext  builder val i64 "off_i64")))))

(defun %gen-nvvm-tma-bulk-tensor-g2s-2d-base (builder module dst-smem-ptr mbar-ptr tensormap-ptr coord0 coord1
                                         &optional (mcast-mask 0) (mcast-p nil))
  "Emits @llvm.nvvm.cp.async.bulk.tensor.g2s.tile.2d(dst_smem, mbar, tensormap, x, y, mcast,
   cachehint, flag_mcast, flag_cachehint).

   Endeavor 152: the intrinsic ALREADY carried the multicast operands -- an i16 destination
   mask and an i1 enable flag -- which Endeavor 137 passed as immarg 0.  Multicast is therefore
   plumbing those two, not a new instruction: with the flag set the emitted PTX gains
   `.multicast::cluster` and the ctaMask operand.

   Endeavour 198: %gen-nvvm-tma-bulk-tensor-g2s-2d (below) issues one of these per box."
  (let* ((fn-name  "llvm.nvvm.cp.async.bulk.tensor.g2s.tile.2d")
         (void     (llvm-void-type))
         (i8       (llvm-int8-type))
         (i16      (llvm-int16-type))
         (i32      (llvm-int32-type))
         (i64      (llvm-int64-type))
         (i1       (llvm-int1-type))
         (ptr-as3  (llvm-pointer-type i8 3))
         (ptr-gen  (llvm-pointer-type i8 0))
         (n        9)
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count n)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) ptr-as3)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) ptr-as3)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 2) ptr-gen)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 3) i32)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 4) i32)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 5) i16)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 6) i64)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 7) i1)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 8) i1)
                        arr))
         (fn-type  (llvm-function-type void param-types n nil))
         (fn       (%spirv-get-or-create-fn module fn-name void param-types n))
         (args     (cffi:foreign-alloc 'llvm-value-ref :count n)))
    (setf (cffi:mem-aref args 'llvm-value-ref 0) dst-smem-ptr)
    (setf (cffi:mem-aref args 'llvm-value-ref 1) mbar-ptr)
    (setf (cffi:mem-aref args 'llvm-value-ref 2) tensormap-ptr)
    (setf (cffi:mem-aref args 'llvm-value-ref 3) coord0)
    (setf (cffi:mem-aref args 'llvm-value-ref 4) coord1)
    ;; Endeavor 152 step 10b: MCAST-MASK is an integer for a compile-time mask (the 1-D
    ;; case) or an already-built i16 LLVM value for an N-D group, whose mask depends on the
    ;; workgroup's position in the cluster.  Accepting both keeps every existing caller.
    (setf (cffi:mem-aref args 'llvm-value-ref 5)
          (if (integerp mcast-mask) (llvm-const-int i16 mcast-mask nil) mcast-mask))
    (setf (cffi:mem-aref args 'llvm-value-ref 6) (llvm-const-int i64 0 nil))
    (setf (cffi:mem-aref args 'llvm-value-ref 7) (llvm-const-int i1 (if mcast-p 1 0) nil))
    (setf (cffi:mem-aref args 'llvm-value-ref 8) (llvm-const-int i1 0 nil))
    (let ((call (llvm-build-call2 builder fn-type fn args n "")))
      (cffi:foreign-free args)
      (cffi:foreign-free param-types)
      call)))

(defun %gen-nvvm-tma-bulk-tensor-g2s-2d (builder module dst-smem-ptr mbar-ptr tensormap-ptr coord0 coord1
                                         &optional (mcast-mask 0) (mcast-p nil))
  "Emits @llvm.nvvm.cp.async.bulk.tensor.g2s.tile.2d (see the original).
   Endeavour 198: under *198-current-tma-split*, C copies -- box j to DST + j*BOX-BYTES at x COORD0 +
   j*INNER.  All C land on the same mbarrier, whose expect_tx already counts the whole tile."
  (let ((split *198-current-tma-split*))
    (if (null split)
        (%gen-nvvm-tma-bulk-tensor-g2s-2d-base builder module dst-smem-ptr mbar-ptr
                 tensormap-ptr coord0 coord1 mcast-mask mcast-p)
        (let ((i32 (llvm-int32-type)) (i8 (llvm-int8-type)))
          (log:debug "198 codegen: TMA copy as ~a boxes" (getf split :count))
          (dotimes (j (getf split :count))
            (let ((dst (if (zerop j) dst-smem-ptr
                           (let ((idx (cffi:foreign-alloc :pointer :count 1)))
                             (setf (cffi:mem-aref idx :pointer 0)
                                   (llvm-const-int i32 (* j (getf split :box-bytes)) nil))
                             (llvm-build-in-bounds-gep2 builder i8 dst-smem-ptr idx 1
                                                        (format nil "tma_box~d" j)))))
                  (x (if (zerop j) coord0
                         (llvm-build-add builder coord0 (llvm-const-int i32 (* j (getf split :inner)) nil)
                                         (format nil "tma_x~d" j)))))
              (%gen-nvvm-tma-bulk-tensor-g2s-2d-base builder module dst mbar-ptr
                       tensormap-ptr x coord1 mcast-mask mcast-p)))))))

(defun %gen-nvvm-tma-mbar-global (module &optional (count 1))
  "Creates a fresh per-CTA SLM mbarrier object: a module-level addrspace(3) global with an undef
   initializer (shared memory is not statically initialized).  Returns the global value (a ptr
   addrspace(3) to the FIRST mbarrier).  Endeavor 137: the mbarrier is a plain shared global, so
   it needs none of the CUtensorMap implicit-arg machinery (that is for the descriptor).
   Endeavor 138: COUNT > 1 allocates a [COUNT x i64] RING of mbarriers — a single barrier is just
   a ring of 1, and (ring-get r i) is (base + i*8)."
  (let* ((i64       (llvm-int64-type))
         (ty        (if (> count 1) (crisp.llvm-bindings::llvm-array-type i64 count) i64))
         (mbar-name (format nil "__crisp_mbar_~a" (incf *tma-mbar-counter*)))
         (gv        (crisp.llvm-bindings:llvm-add-global-in-addrspace module ty mbar-name 3)))
    (crisp.llvm-bindings:llvm-set-initializer gv (llvm-get-undef ty))
    gv))

(defun %gen-nvvm-mbar-slot-ptr (builder mbar-base i)
  "Address of mbarrier slot I within an mbarrier ring (i8-indexed: each mbarrier is 8 bytes)."
  (if (zerop i)
      mbar-base
      (let* ((i8   (llvm-int8-type))
             (idx  (llvm-const-int (llvm-int64-type) (* i 8) nil))
             (args (cffi:foreign-alloc 'llvm-value-ref :count 1)))
        (setf (cffi:mem-aref args 'llvm-value-ref 0) idx)
        (llvm-build-in-bounds-gep2 builder i8 mbar-base args 1
                                   (format nil "mbar_slot_~a" i)))))

(defun %build-inline-asm-call (builder ret-type param-types arg-vals asm-str constraints)
  "Builds a call to an inline-asm value (Endeavor 137 TMA).  RET-TYPE is the llvm result type
   (void for a statement).  PARAM-TYPES / ARG-VALS are parallel lists of llvm types / values.
   ASM-STR uses $0.. operand placeholders (output constraints first).  Always side-effecting
   (these are barrier/DMA ops), ATT dialect (0)."
  (let* ((n       (length param-types))
         (ptypes  (if (zerop n) (cffi:null-pointer)
                      (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count n)))
                        (loop for pt in param-types for i from 0
                              do (setf (cffi:mem-aref arr 'llvm-type-ref i) pt))
                        arr)))
         (args    (if (zerop n) (cffi:null-pointer)
                      (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count n)))
                        (loop for a in arg-vals for i from 0
                              do (setf (cffi:mem-aref arr 'llvm-value-ref i) a))
                        arr)))
         (fn-type (llvm-function-type ret-type ptypes n nil))
         (asm-val (crisp.llvm-bindings::llvm-get-inline-asm
                   fn-type asm-str (length asm-str) constraints (length constraints)
                   1 0 0 0)))
    (llvm-build-call2 builder fn-type asm-val args n "")))

(defun %gen-nvvm-fence-proxy-async-shared (builder)
  "Inline PTX: fence.proxy.async.shared::cta;  Makes the mbarrier.init visible to the async
   (TMA) proxy before the bulk copy is issued.  Emitted by the leader thread after init."
  (%build-inline-asm-call builder (llvm-void-type) nil nil
                          "fence.proxy.async.shared::cta;" ""))

(defun %gen-nvvm-fence-acq-rel (builder scope)
  "Inline PTX: fence.acq_rel.<SCOPE>;  SCOPE is \"cta\" or \"cluster\".  Endeavour 209 (F-209-4):
   emitted by EVERY lane before a leader-only mbarrier.arrive, so that all the lanes' prior
   shared-memory reads are ordered before the release.  A one-lane arrive releases only that lane's
   own accesses; without this the producer's next TMA could land under the other 31 lanes' loads
   (H100 metal, chapter 6 f64: 0.1-0.25% of C wrong; fixed by exactly this fence, -4% speed).
   The ~{memory} clobber keeps LLVM from moving loads or stores across it."
  (%build-inline-asm-call builder (llvm-void-type) nil nil
                          (concatenate 'string "fence.acq_rel." scope ";")
                          "~{memory}"))

(defun %gen-nvvm-mbarrier-arrive-expect-tx (builder mbar-addr-i32 tx-bytes-i32)
  "Inline PTX: mbarrier.arrive.expect_tx.shared::cta.b64 _, [bar], tx;  Announces the expected
   transaction byte count for the bulk copy that follows.  MBAR-ADDR-I32 is the 32-bit shared
   address of the mbarrier (ptrtoint of the addrspace(3) ptr); leader-only."
  (let ((i32 (llvm-int32-type)))
    (%build-inline-asm-call builder (llvm-void-type) (list i32 i32)
                            (list mbar-addr-i32 tx-bytes-i32)
                            "mbarrier.arrive.expect_tx.shared::cta.b64 _, [$0], $1;"
                            "r,r")))

(defun %gen-nvvm-mbarrier-try-wait-parity (builder mbar-addr-i32 phase-i32)
  "Inline PTX: try_wait.parity -> i32 (1 if the barrier's phase flipped, else 0).  Wrapped so
   the caller can spin in an LLVM loop (no label in the asm).
   Endeavour 193: in a module that can die, each spin also checks the die record.  A may-die waiter
   unwinds (flag + return); any other waiter leaves the wait (returns 1).  A dead producer would
   otherwise hang its consumers (H100 probe, put_temp_files_here/logging-probes/FINDINGS.md)."
  (let* ((i32 (llvm-int32-type))
         (complete (%build-inline-asm-call builder i32 (list i32 i32)
                                           (list mbar-addr-i32 phase-i32)
                                           "{ .reg .pred p; mbarrier.try_wait.parity.shared::cta.b64 p, [$1], $2; selp.u32 $0, 1, 0, p; }"
                                           "=r,r,r")))
    (if (not (%193-module-can-die-p))
        complete
        (let* ((fn (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
               (module (llvm-get-global-parent fn))
               (site (%193-load-die-site-relaxed builder module))
               (dead (llvm-build-icmp builder +llvm-int-ne+ site (llvm-const-int i32 0 0) "someone_died")))
          (log:info "193: die check in an mbarrier wait (~a)" (if *die-flag-ptr* "unwind" "leave the wait"))
          (if *die-flag-ptr*
              (let ((bail (llvm-append-basic-block fn "wait_die_bail"))
                    (cont (llvm-append-basic-block fn "wait_die_cont")))
                (llvm-build-cond-br builder dead bail cont)
                (llvm-position-builder-at-end builder bail)
                (llvm-build-store builder (llvm-const-int i32 1 0) *die-flag-ptr*)
                (%193-build-bail-return builder)
                (llvm-position-builder-at-end builder cont)
                complete)
              (crisp.llvm-bindings::llvm-build-or builder complete (llvm-build-zext builder dead i32 "died_i32") "done_or_died"))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 197 -- packed accumulator stores: %pair-ok-p and %store-pair codegen
;;;; See tests/spec/197-packed-stores/packed-stores.md.
;;;; ----------------------------------------------------------------------

(defun %197-aref-element-pointer (aref-node builder module var-env di-builder di-scope location-map what)
  "Endeavour 197.  The element address of an aref node: its third return value (the loaded r-value
   is dead and opt removes it -- the %cp-async-copy-elem idiom)."
  (multiple-value-bind (v ign ptr)
      (generate-node-ir aref-node builder module var-env di-builder di-scope location-map)
    (declare (ignore v ign))
    (unless ptr
      (error "~a: aref did not yield an element pointer (~a)" what aref-node))
    ptr))

(defmethod generate-node-ir ((node semantic-pair-ok-p) builder module var-env
                              di-builder di-scope location-map)
  "Endeavour 197.  i32 (p1 - p0 == bytes) & ((p0 & (2*bytes - 1)) == 0), zero-extended like a comparison."
  (let* ((bytes (semantic-pair-ok-p-elem-bytes node))
         (i64 (llvm-int64-type))
         (p0 (%197-aref-element-pointer (semantic-pair-ok-p-place0-node node) builder module var-env
                                         di-builder di-scope location-map "%pair-ok-p"))
         (p1 (%197-aref-element-pointer (semantic-pair-ok-p-place1-node node) builder module var-env
                                         di-builder di-scope location-map "%pair-ok-p"))
         (a0 (llvm-build-ptr-to-int builder p0 i64 "pair_a0"))
         (a1 (llvm-build-ptr-to-int builder p1 i64 "pair_a1"))
         (adjacent (llvm-build-icmp builder +llvm-int-eq+ (llvm-build-sub builder a1 a0 "pair_gap")
                                    (llvm-const-int i64 bytes nil) "pair_adjacent"))
         (aligned (llvm-build-icmp builder +llvm-int-eq+
                                   (crisp.llvm-bindings::llvm-build-and builder a0 (llvm-const-int i64 (1- (* 2 bytes)) nil)
                                                   "pair_misalign")
                                   (llvm-const-int i64 0 nil) "pair_aligned"))
         (ok (crisp.llvm-bindings::llvm-build-and builder adjacent aligned "pair_ok")))
    (log:debug "197 codegen %pair-ok-p: elem-bytes=~a" bytes)
    (values (llvm-build-zext builder ok (llvm-int32-type) "pair_ok_ext") nil)))

(defmethod generate-node-ir ((node semantic-store-pair) builder module var-env
                              di-builder di-scope location-map)
  "Endeavour 197.  insertelement LO, HI into <2 x T>; one store at P0, aligned to 2 x elem-bytes
   (NVPTX: st.global.b32 for a half / bf16 pair, st.global.v2.f32 for float, v2.f64 for double)."
  (let* ((bytes (semantic-store-pair-elem-bytes node))
         (ptr (%197-aref-element-pointer (semantic-store-pair-place-node node) builder module var-env
                                          di-builder di-scope location-map "%store-pair"))
         (lo-node (semantic-store-pair-lo-node node))
         (hi-node (semantic-store-pair-hi-node node))
         (lo (extract-primary-value builder (generate-node-ir lo-node builder module var-env
                                                              di-builder di-scope location-map)
                                    (semantic-node-type lo-node)))
         (hi (extract-primary-value builder (generate-node-ir hi-node builder module var-env
                                                              di-builder di-scope location-map)
                                    (semantic-node-type hi-node)))
         (vec-ty (llvm-vector-type (llvm-type-of lo) 2))
         (i32 (llvm-int32-type))
         (v (llvm-build-insert-element builder (llvm-get-undef vec-ty) lo (llvm-const-int i32 0 nil) "pair_lo"))
         (v (llvm-build-insert-element builder v hi (llvm-const-int i32 1 nil) "pair_hi"))
         (st (llvm-build-store builder v ptr)))
    (crisp.llvm-bindings::llvm-set-alignment st (* 2 bytes))
    (log:debug "197 codegen %store-pair: <2 x ~a-byte> align ~a" bytes (* 2 bytes))
    (values nil nil)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 215 -- 16-byte tcgen05 epilogue stores: %run-ok-p and %store-run codegen
;;;; See tests/spec/215-tcgen05-vector-stores/tcgen05-vector-stores.md.
;;;; ----------------------------------------------------------------------

(defmethod generate-node-ir ((node semantic-run-ok-p) builder module var-env
                              di-builder di-scope location-map)
  "Endeavour 215.  i32 (p1 - p0 == bytes) & ((p0 & 15) == 0), zero-extended like a comparison.  The
   adjacency test proves the row's stride is one element, so every run starting at P0 is contiguous."
  (let* ((bytes (semantic-run-ok-p-elem-bytes node))
         (i64 (llvm-int64-type))
         (p0 (%197-aref-element-pointer (semantic-run-ok-p-place0-node node) builder module var-env
                                         di-builder di-scope location-map "%run-ok-p"))
         (p1 (%197-aref-element-pointer (semantic-run-ok-p-place1-node node) builder module var-env
                                         di-builder di-scope location-map "%run-ok-p"))
         (a0 (llvm-build-ptr-to-int builder p0 i64 "run_a0"))
         (a1 (llvm-build-ptr-to-int builder p1 i64 "run_a1"))
         (adjacent (llvm-build-icmp builder +llvm-int-eq+ (llvm-build-sub builder a1 a0 "run_gap")
                                    (llvm-const-int i64 bytes nil) "run_adjacent"))
         (aligned (llvm-build-icmp builder +llvm-int-eq+
                                   (crisp.llvm-bindings::llvm-build-and builder a0 (llvm-const-int i64 15 nil)
                                                                         "run_misalign")
                                   (llvm-const-int i64 0 nil) "run_aligned"))
         (ok (crisp.llvm-bindings::llvm-build-and builder adjacent aligned "run_ok")))
    (log:debug "215 codegen %run-ok-p: elem-bytes=~a" bytes)
    (values (llvm-build-zext builder ok (llvm-int32-type) "run_ok_ext") nil)))

(defmethod generate-node-ir ((node semantic-store-run) builder module var-env
                              di-builder di-scope location-map)
  "Endeavour 215.  The n values as n*bytes/16 stores of <16/bytes x T>, each aligned to 16, the k-th at
   element offset k*16/bytes from P0 (NVPTX: st.global.v4.b32 for 8 halves / bf16s or 4 floats,
   st.global.v2.b64 for 2 doubles)."
  (let* ((bytes (semantic-store-run-elem-bytes node))
         (per (floor 16 bytes))
         (ptr (%197-aref-element-pointer (semantic-store-run-place-node node) builder module var-env
                                          di-builder di-scope location-map "%store-run"))
         (vals (mapcar (lambda (vn)
                         (extract-primary-value builder (generate-node-ir vn builder module var-env
                                                                          di-builder di-scope location-map)
                                                (semantic-node-type vn)))
                       (semantic-store-run-value-nodes node)))
         (elem-ty (llvm-type-of (first vals)))
         (vec-ty (llvm-vector-type elem-ty per))
         (i32 (llvm-int32-type))
         (i64 (llvm-int64-type)))
    (loop for k from 0
          for group on vals by (lambda (l) (nthcdr per l))
          do (let ((v (llvm-get-undef vec-ty))
                   (addr (if (zerop k)
                             ptr
                             (cffi:with-foreign-object (indices :pointer 1)
                               (setf (cffi:mem-aref indices :pointer 0) (llvm-const-int i64 (* k per) nil))
                               (llvm-build-in-bounds-gep2 builder elem-ty ptr indices 1 "run_ptr")))))
               (loop for x in group
                     for i below per
                     do (setf v (llvm-build-insert-element builder v x (llvm-const-int i32 i nil) "run_elt")))
               (crisp.llvm-bindings::llvm-set-alignment (llvm-build-store builder v addr) 16)))
    (log:debug "215 codegen %store-run: ~a values, ~a x <~a x ~a-byte> align 16"
               (length vals) (floor (length vals) per) per bytes)
    (values nil nil)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 199 -- (store-tile-at ... :via :tma) codegen: stmatrix staging + TMA stores
;;;; See tests/spec/199-tma-store/tma-store.md.
;;;; ----------------------------------------------------------------------

(defun %199-asm (builder arg-types args asm constraints)
  "Endeavour 199.  A void, side-effecting inline-PTX statement; a memory clobber is always added (these
   write or order shared memory LLVM cannot see)."
  (%build-inline-asm-call builder (llvm-void-type) arg-types args asm
                          (if (string= constraints "") "~{memory}"
                              (concatenate 'string constraints ",~{memory}"))))

(defun %199-linear-tid (builder module one-d-p)
  "Endeavour 199.  The thread's linear index in its block: tid.x, or x + ntid.x * (y + ntid.y * z)."
  (if one-d-p
      (%gen-nvvm-read-tid-x builder module)
      (let ((x  (%gen-nvvm-read-tid-x builder module))
            (y  (%gen-nvvm-read-tid-y builder module))
            (z  (%gen-nvvm-read-tid-z builder module))
            (nx (%gen-nvvm-read-ntid-x builder module))
            (ny (%gen-nvvm-read-ntid-y builder module)))
        (llvm-build-add builder x
                        (llvm-build-mul builder nx
                                        (llvm-build-add builder y (llvm-build-mul builder ny z "tid_zy") "tid_yz")
                                        "tid_xyz")
                        "tid_lin"))))

(defun %199-stage-base-i32 (builder var-env node)
  "Endeavour 199.  The staging buffer's shared address (i32) from its implicit scratch record: the
   record's first field, descended through nested structs (the storage handle) to the data pointer."
  (let* ((stage (semantic-wgmma-tma-store-stage node))
         (spec  (semantic-wgmma-tma-store-stage-spec node))
         (slot  (gethash stage var-env)))
    (unless slot
      (error "store-tile-at :via :tma: missing implicit staging argument ~a (var-env keys ~s)"
             stage (alexandria:hash-table-keys var-env)))
    (let* ((sty (ensure-struct-llvm-type (mangle-template-struct-name (first spec) (rest spec))))
           (v   (llvm-build-load2 builder sty slot "tma_stage_rec")))
      (loop repeat 4
            for kind = (crisp.llvm-bindings::llvm-get-type-kind (llvm-type-of v))
            do (log:debug "199 staging record: type kind ~a" kind)
               (cl:cond
                 ((= kind crisp.llvm-bindings::+llvm-pointer-type-kind+)
                  (return-from %199-stage-base-i32
                    (llvm-build-ptr-to-int builder v (llvm-int32-type) "tma_stage_addr")))
                 ((= kind crisp.llvm-bindings::+llvm-struct-type-kind+)
                  (setf v (llvm-build-extract-value builder v 0 "tma_stage_field")))
                 (t (cl:return))))
      (error "store-tile-at :via :tma: no data pointer at the head of the staging record ~a" spec))))

(defmethod generate-node-ir ((node semantic-wgmma-tma-store) builder module var-env
                             di-builder di-scope location-map)
  "Endeavour 199.  Per warp: the 16 rows it owns, one pair of 64-column boxes at a time --
     cvt pairs to f16x2 / bf16x2 -> stmatrix.x4 into its 4 KB staging slice (two 16x64 boxes laid out
     as SWIZZLE_128B: 16-byte chunk c of row r lives at chunk c ^ (r mod 8)) -> fence.proxy.async,
     bar.warp.sync -> lane 0: one TMA store per box, commit.
   Lane 0 waits for the slice's reads before it is rewritten and once at the end.

   stmatrix.x4 lane addressing: lanes 8k..8k+7 give the 8 row addresses of matrix k; matrix order is
   (n8 block j, rows 0-7), (j, rows 8-15), (j+1, rows 0-7), (j+1, rows 8-15), and each register is the
   thread's m16n8 C fragment pair (row lane/4, columns 2(lane mod 4), +1) -- the wgmma accumulator layout,
   member 4j + 2h and 4j + 2h + 1 for n8 block j and row half h."
  (let* ((i32   (llvm-int32-type))
         (i64   (llvm-int64-type))
         (n     (semantic-wgmma-tma-store-n node))
         (boxes (floor n 64))
         (bf16-p (string= (symbol-name (semantic-wgmma-tma-store-element node)) "BFLOAT16"))
         (h16   (if bf16-p (crisp.llvm-bindings::llvm-bfloat-type) (crisp.llvm-bindings::llvm-half-type)))
         (v2f   (llvm-vector-type (llvm-float-type) 2))
         (v2h   (llvm-vector-type h16 2))
         (tile-node (semantic-wgmma-tma-store-tile-node node))
         (wgv   (extract-primary-value builder
                                       (generate-node-ir tile-node builder module var-env
                                                         di-builder di-scope location-map)
                                       (semantic-node-type tile-node)))
         (row-node (semantic-wgmma-tma-store-row-node node))
         (col-node (semantic-wgmma-tma-store-col-node node))
         (row0  (extract-primary-value builder
                                       (generate-node-ir row-node builder module var-env
                                                         di-builder di-scope location-map)
                                       (semantic-node-type row-node)))
         (col0  (extract-primary-value builder
                                       (generate-node-ir col-node builder module var-env
                                                         di-builder di-scope location-map)
                                       (semantic-node-type col-node)))
         (desc  (%tma-lookup-descriptor-ptr builder var-env (semantic-wgmma-tma-store-dest-sym node)
                                            (llvm-pointer-type (llvm-int8-type) 1))))
    (unless desc
      (error "store-tile-at :via :tma: no CUtensorMap descriptor for ~a in var-env"
             (semantic-wgmma-tma-store-dest-sym node)))
    (flet ((k (v) (llvm-const-int i32 v nil)))
      (let* ((tmap  (llvm-build-ptr-to-int
                     builder (llvm-build-addrspace-cast builder desc (llvm-pointer-type (llvm-int8-type) 0)
                                                        "tma_store_map")
                     i64 "tma_store_map_i64"))
             (tid   (%199-linear-tid builder module (semantic-wgmma-tma-store-one-d-p node)))
             (lane  (crisp.llvm-bindings::llvm-build-and builder tid (k 31) "tma_lane"))
             (warp  (crisp.llvm-bindings::llvm-build-l-shr builder tid (k 5) "tma_warp"))
             (wq    (crisp.llvm-bindings::llvm-build-and builder warp (k 3) "tma_wq"))
             (stage (%199-stage-base-i32 builder var-env node))
             (align (crisp.llvm-bindings::llvm-build-and builder (llvm-build-add builder stage (k 1023) "stage_pad")
                                    (k #xFFFFFC00) "stage_1k"))
             (base  (llvm-build-add builder align
                                    (llvm-build-mul builder warp (k *199-stage-bytes-per-warp*) "slice_off")
                                    "tma_slice"))
             (y     (llvm-build-add builder row0 (crisp.llvm-bindings::llvm-build-shl builder wq (k 4) "wq16") "tma_y"))
             (i     (crisp.llvm-bindings::llvm-build-and builder lane (k 7) "sm_i"))
             (h     (crisp.llvm-bindings::llvm-build-and builder (crisp.llvm-bindings::llvm-build-l-shr builder lane (k 3) "l3") (k 1) "sm_h"))
             (dj    (crisp.llvm-bindings::llvm-build-l-shr builder lane (k 4) "sm_dj"))
             (rowoff (crisp.llvm-bindings::llvm-build-shl builder
                                     (llvm-build-add builder (crisp.llvm-bindings::llvm-build-shl builder h (k 3) "h8") i "sm_r")
                                     (k 7) "sm_rowoff"))
             (addr  (make-array '(2 4)))
             (packed (make-hash-table :test 'equal)))
        ;; stmatrix lane addresses: box b of the slice, 16-byte chunk (2m + dj) of row (8h + i), swizzled
        (dotimes (m 4)
          (let* ((chunk (crisp.llvm-bindings::llvm-build-xor builder (llvm-build-add builder dj (k (* 2 m)) "sm_c") i "sm_cx"))
                 (off   (llvm-build-add builder (crisp.llvm-bindings::llvm-build-shl builder chunk (k 4) "sm_c16") rowoff "sm_off"))
                 (a0    (llvm-build-add builder base off "sm_a0")))
            (setf (aref addr 0 m) a0
                  (aref addr 1 m) (llvm-build-add builder a0 (k 2048) "sm_a1"))))
        ;; each n8 block j, row half h: members 4j+2h, 4j+2h+1 -> one 16-bit pair in an i32
        (dotimes (j (floor n 8))
          (dotimes (hh 2)
            (let* ((lo (llvm-build-extract-value builder wgv (+ (* 4 j) (* 2 hh)) "acc_lo"))
                   (hi (llvm-build-extract-value builder wgv (+ (* 4 j) (* 2 hh) 1) "acc_hi"))
                   (v  (llvm-build-insert-element builder (llvm-get-undef v2f) lo (k 0) "acc_pair_lo"))
                   (v  (llvm-build-insert-element builder v hi (k 1) "acc_pair"))
                   (c  (llvm-build-fp-trunc builder v v2h "acc_cvt")))
              (setf (gethash (cons j hh) packed) (llvm-build-bit-cast builder c i32 "acc_b32")))))
        (loop for p from 0 below (ceiling boxes 2)
              do (when (plusp p)
                   (%199-asm builder (list i32) (list lane)
                             "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.wait_group.read 0; }" "r")
                   (%199-asm builder nil nil "bar.warp.sync -1;" ""))
                 (loop for b from (* 2 p) below (min boxes (+ (* 2 p) 2))
                       for bl = (- b (* 2 p))
                       do (loop for j from (* 8 b) below (+ (* 8 b) 8) by 2
                                do (%199-asm builder (list i32 i32 i32 i32 i32)
                                             (list (aref addr bl (floor (mod j 8) 2))
                                                   (gethash (cons j 0) packed) (gethash (cons j 1) packed)
                                                   (gethash (cons (1+ j) 0) packed) (gethash (cons (1+ j) 1) packed))
                                             "stmatrix.sync.aligned.m8n8.x4.shared.b16 [$0], {$1, $2, $3, $4};"
                                             "r,r,r,r,r")))
                 (%199-asm builder nil nil "fence.proxy.async.shared::cta;" "")
                 (%199-asm builder nil nil "bar.warp.sync -1;" "")
                 (loop for b from (* 2 p) below (min boxes (+ (* 2 p) 2))
                       for bl = (- b (* 2 p))
                       do (%199-asm builder (list i32 i64 i32 i32 i32)
                                    (list lane tmap
                                          (llvm-build-add builder col0 (k (* 64 b)) "tma_x")
                                          y
                                          (if (zerop bl) base (llvm-build-add builder base (k 2048) "tma_src")))
                                    "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.tensor.2d.global.shared::cta.bulk_group [$1, {$2, $3}], [$4]; }"
                                    "r,l,r,r,r"))
                 (%199-asm builder (list i32) (list lane)
                           "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.commit_group; }" "r"))
        (%199-asm builder (list i32) (list lane)
                  "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.wait_group.read 0; }" "r")
        (%199-asm builder nil nil "bar.warp.sync -1;" "")
        (log:debug "199 codegen :via :tma: N=~a boxes=~a ~a" n boxes (if bf16-p "bf16" "f16"))
        (values nil nil)))))

(defun %210-tensor-map-spec-p (type-spec)
  "Endeavour 210.  True when TYPE-SPEC is a CUDA TMA descriptor type, (TENSOR-MAP SRC)."
  (and (consp type-spec) (symbolp (first type-spec))
       (string-equal (symbol-name (first type-spec)) "TENSOR-MAP")))

(defun %tma-lookup-descriptor-ptr (builder var-env src-name glob-ptr-type)
  "Endeavor 137 Phase 2b: reconstruct the CUtensorMap descriptor implicit-arg name
   (SRC_TENSORMAP_FROM_FN -- the same deterministic name the scan pass registered) and LOAD the
   descriptor pointer from its var-env slot (implicit params are alloca'd like every param).
   Returns the ptr or NIL if absent (no src symbol / not registered), so the caller falls back to
   the Phase-2a stand-in.

   Endeavour 210: the descriptor is a GENERIC pointer (the __grid_constant__ parameter's address),
   so it is loaded as addrspace 0 whatever GLOB-PTR-TYPE the caller passes -- loading it as
   addrspace 1 would reinterpret a param-space address as a global one.  The callers' addrspace
   casts to generic are then no-ops (LLVM returns the value unchanged).  GLOB-PTR-TYPE is kept for
   the callers and ignored."
  (declare (ignore glob-ptr-type))
  (when (and src-name (symbolp src-name) *compiler-context*)
    (let* ((fn    (compiler-context-current-compiling-function *compiler-context*))
           (uname (intern (format nil "~a_TENSORMAP_FROM_~a" src-name fn) (symbol-package src-name)))
           (slot  (gethash uname var-env)))
      (when slot
        (llvm-build-load2 builder (llvm-pointer-type (llvm-int8-type) 0) slot "tma_desc_ptr")))))

(defun %gen-nvvm-read-tid-x (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.tid.x() → i32 (per-thread tid in X)."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.tid.x")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "tid_x")))

(defun %gen-nvvm-read-tid-y (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.tid.y() → i32."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.tid.y")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "tid_y")))

(defun %gen-nvvm-read-tid-z (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.tid.z() → i32."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.tid.z")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "tid_z")))

(defun %gen-nvvm-read-ntid-x (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.ntid.x() → i32."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.ntid.x")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "ntid_x")))

(defun %gen-nvvm-read-ntid-y (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.ntid.y() → i32."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.ntid.y")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "ntid_y")))

(defun %gen-nvvm-read-ntid-z (builder module)
  "Emits @llvm.nvvm.read.ptx.sreg.ntid.z() → i32."
  (let* ((fn-name  "llvm.nvvm.read.ptx.sreg.ntid.z")
         (i32-type (llvm-int32-type))
         (fn-type  (llvm-function-type i32-type (cffi:null-pointer) 0 nil))
         (fn       (%spirv-get-or-create-fn module fn-name i32-type
                                            (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "ntid_z")))

(defun %vector-elem-type (tile-type-spec)
  "Returns the element type symbol from a (vector ELEM ...) or (tensor
   ELEM ...) type spec, walking through aliases."
  (let* ((resolved (resolve-type-alias tile-type-spec))
         (canon    (canonicalize-type-specifier resolved)))
    (cond
     ((and (listp canon) (>= (length canon) 2)
           (symbolp (first canon))
           (or (string-equal (symbol-name (first canon)) "VECTOR")
               (string-equal (symbol-name (first canon)) "TENSOR")))
      (second canon))
     ((and (listp canon) (= (length canon) 1) (symbolp (first canon))
           (let ((name (symbol-name (first canon))))
             (or (alexandria:starts-with-subseq "TENSOR_" name)
                 (alexandria:starts-with-subseq "VECTOR_" name))))
      (let* ((name (symbol-name (first canon)))
             (parts (uiop:split-string name :separator "_")))
        (intern (second parts) :crisp.compiler)))
     (t (error "%vector-elem-type: can't extract element type from ~S" canon)))))

;; --- Endeavor 136 (Chapter 1, SPIR-V): OpGroupAsyncCopy / OpGroupWaitEvents -----------
;; We mirror clang's OpenCL builtin call shapes exactly so the LLVM-SPIRV translator lowers
;; them to the real opcodes (proven: async_work_group_copy -> OpGroupAsyncCopy, zero imports;
;; runs on Intel Arc B580).  The event chains through a target("spirv.Event") slot the barrier
;; owns (passed around as an i64 via ptrtoint/inttoptr so it rides the ulong barrier binding).

(defun %spirv-event-type (module)
  "The target(\"spirv.Event\") LLVM type — the OpTypeEvent used by OpGroupAsyncCopy."
  (crisp.llvm-bindings::llvm-target-ext-type-in-context
   (crisp.llvm-bindings::llvm-get-module-context module)
   "spirv.Event" (cffi:null-pointer) 0 (cffi:null-pointer) 0))

(defun %spirv-mangle-elem (elem-type)
  "Itanium single-char mangle for the element type in the async_work_group_copy name."
  (case elem-type
    (float "f") (double "d")
    (int "i") (uint "j")
    (long "l") (ulong "m")
    (char "c") (uchar "h")
    (short "s") (ushort "t")
    ;; Endeavour 156: an async copy MOVES BYTES and never interprets them, and a bf16 is 16 bits.
    ;; It mangles as a short for the same reason endeavour 155 gives bf16 the i16 LLVM type: the
    ;; float-ness is carried elsewhere and is irrelevant to a memcpy.
    (bfloat16 "s")
    (t (error "spirv async copy: unsupported element type ~S (need f/d/i/j/l/m/...)" elem-type))))

(defun %gen-spirv-async-work-group-copy (builder module dst-as3 src-as1 num-i64 event-in elem-type)
  "Emit %e = call async_work_group_copy(dst, src, num, event-in) -> spirv.Event.
   Mangling mirrors clang so llvm-spirv lowers it to OpGroupAsyncCopy."
  (let* ((ev-type (%spirv-event-type module))
         (m       (%spirv-mangle-elem elem-type))
         (i8      (llvm-int8-type))
         (as3     (llvm-pointer-type i8 3))
         (as1     (llvm-pointer-type i8 1))
         (i64     (llvm-int64-type))
         (fn-name (format nil "_Z21async_work_group_copyPU3AS3~aPU3AS1K~am9ocl_event" m m))
         (param-types (cffi:foreign-alloc 'llvm-type-ref :count 4)))
    (setf (cffi:mem-aref param-types 'llvm-type-ref 0) as3)
    (setf (cffi:mem-aref param-types 'llvm-type-ref 1) as1)
    (setf (cffi:mem-aref param-types 'llvm-type-ref 2) i64)
    (setf (cffi:mem-aref param-types 'llvm-type-ref 3) ev-type)
    (let* ((fn-type (llvm-function-type ev-type param-types 4 nil))
           (fn      (%spirv-get-or-create-fn module fn-name ev-type param-types 4))
           (args    (cffi:foreign-alloc 'llvm-value-ref :count 4)))
      ;; spir_func (75) — the translator recognises OpenCL builtins by mangled name +
      ;; this calling convention; without it the call is left as an unresolved Import.
      (crisp.llvm-bindings::llvm-set-function-call-conv fn 75)
      (setf (cffi:mem-aref args 'llvm-value-ref 0) dst-as3)
      (setf (cffi:mem-aref args 'llvm-value-ref 1) src-as1)
      (setf (cffi:mem-aref args 'llvm-value-ref 2) num-i64)
      (setf (cffi:mem-aref args 'llvm-value-ref 3) event-in)
      (let ((call (llvm-build-call2 builder fn-type fn args 4 "awgc_evt")))
        (crisp.llvm-bindings::llvm-set-instruction-call-conv call 75)
        call))))

(defun %gen-spirv-wait-group-events (builder module events-as4-ptr)
  "Emit call wait_group_events(1, events) -> void.  Lowers to OpGroupWaitEvents."
  (let* ((void    (llvm-void-type))
         (i32     (llvm-int32-type))
         (i8      (llvm-int8-type))
         (as4     (llvm-pointer-type i8 4))
         (fn-name "_Z17wait_group_eventsiPU3AS49ocl_event")
         (param-types (cffi:foreign-alloc 'llvm-type-ref :count 2)))
    (setf (cffi:mem-aref param-types 'llvm-type-ref 0) i32)
    (setf (cffi:mem-aref param-types 'llvm-type-ref 1) as4)
    (let* ((fn-type (llvm-function-type void param-types 2 nil))
           (fn      (%spirv-get-or-create-fn module fn-name void param-types 2))
           (args    (cffi:foreign-alloc 'llvm-value-ref :count 2)))
      (crisp.llvm-bindings::llvm-set-function-call-conv fn 75)
      (setf (cffi:mem-aref args 'llvm-value-ref 0) (llvm-const-int i32 1 nil))
      (setf (cffi:mem-aref args 'llvm-value-ref 1) events-as4-ptr)
      (let ((call (llvm-build-call2 builder fn-type fn args 2 "")))
        (crisp.llvm-bindings::llvm-set-instruction-call-conv call 75)
        call))))

(defmethod generate-node-ir ((node semantic-make-async-barrier) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136: a :linear async barrier is a PHANTOM on PTX.  On SPIR-V it owns a
   target(\"spirv.Event\") slot.
   Endeavor 152: emits the cluster entry fence after init for a clustered kernel, and scales the
   mbarrier init count by the cluster group extent for a :mode :cluster barrier."
  (when (semantic-make-async-barrier-spirv-event-p node)
    (let* ((ev-type (%spirv-event-type module))
           (slot    (llvm-build-alloca builder ev-type "async_evt_slot")))
      (llvm-build-store builder (crisp.llvm-bindings:llvm-const-null ev-type) slot)
      (return-from generate-node-ir
        (values (llvm-build-ptr-to-int builder slot (llvm-int64-type) "evt_slot_i") nil))))
  (when (and (eq (semantic-make-async-barrier-barrier-mode node) :block)
             (eq *target-backend* :ptx))
    (let* ((i64-type (llvm-int64-type))
           (i32-type (llvm-int32-type))
           (ring-n   (max 1 (semantic-make-async-barrier-ring-count node)))
           (mbar-gv  (%gen-nvvm-tma-mbar-global module ring-n))
           (tid-x    (%gen-nvvm-read-tid-x builder module))
           (tid-y    (%gen-nvvm-read-tid-y builder module))
           (tid-z    (%gen-nvvm-read-tid-z builder module))
           (tid-sum  (llvm-build-add builder (llvm-build-add builder tid-x tid-y "txy") tid-z "txyz"))
           (is-zero  (llvm-build-icmp builder +llvm-int-eq+ tid-sum (llvm-const-int i32-type 0 nil) "is_tid_0"))
           (init-bb  (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "tma_mbar_init"))
           (merge-bb (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "tma_mbar_cont"))
           ;; Endeavor 152: N for a :cluster barrier, else NIL.
           (cl-ext   (gethash node *cluster-barrier-nodes*))
           (base-cnt (max 1 (semantic-make-async-barrier-load-count node)))
           (count    (if (and cl-ext (> cl-ext 1)) (* base-cnt cl-ext) base-cnt)))
      (when (and cl-ext (> cl-ext 1))
        (log:info "cluster barrier: :arrivals ~a x group extent ~a -> mbarrier init count ~a"
                  base-cnt cl-ext count))
      (llvm-build-cond-br builder is-zero init-bb merge-bb)
      (llvm-position-builder-at-end builder init-bb)
      (let ((cnt (llvm-const-int i32-type count nil)))
        (dotimes (i ring-n)
          (%gen-nvvm-mbarrier-init-shared builder module
                                          (%gen-nvvm-mbar-slot-ptr builder mbar-gv i)
                                          cnt)))
      (%gen-nvvm-fence-proxy-async-shared builder)
      (llvm-build-br builder merge-bb)
      (llvm-position-builder-at-end builder merge-bb)
      (%ptx-barrier builder module)
      ;; Publish this workgroup's mbarrier init to its cluster PEERS.  Without it a multicast can
      ;; land in a peer that has not run mbarrier.init yet — measured as `unspecified launch
      ;; failure` on an H100.
      (when (%module-has-cluster-p)
        (%gen-nvvm-cluster-barrier builder))
      (return-from generate-node-ir
        (values (llvm-build-ptr-to-int builder mbar-gv i64-type "mbar_i") nil))))
  (unless (semantic-make-async-barrier-cell-node node)
    (return-from generate-node-ir (values (llvm-const-int (llvm-int64-type) 0 nil) nil)))
  (let* ((cell-val (generate-node-ir (semantic-make-async-barrier-cell-node node) builder module var-env
                                     di-builder di-scope location-map))
         (i32-type (llvm-int32-type))
         (tid-x    (%gen-nvvm-read-tid-x builder module))
         (tid-y    (%gen-nvvm-read-tid-y builder module))
         (tid-z    (%gen-nvvm-read-tid-z builder module))
         (tid-sum  (llvm-build-add builder (llvm-build-add builder tid-x tid-y "txy") tid-z "txyz"))
         (is-zero  (llvm-build-icmp builder +llvm-int-eq+ tid-sum (llvm-const-int i32-type 0 nil) "is_tid_0"))
         (init-bb  (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "mbar_init"))
         (merge-bb (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "mbar_cont")))
    (llvm-build-cond-br builder is-zero init-bb merge-bb)
    (llvm-position-builder-at-end builder init-bb)
    (let* ((ntid-x (%gen-nvvm-read-ntid-x builder module))
           (ntid-y (%gen-nvvm-read-ntid-y builder module))
           (ntid-z (%gen-nvvm-read-ntid-z builder module))
           (wg-size (llvm-build-mul builder (llvm-build-mul builder ntid-x ntid-y "nxy") ntid-z "nxyz"))
           (cell-storage (llvm-build-extract-value builder cell-val 0 "cell_storage"))
           (cell-ptr     (llvm-build-extract-value builder cell-storage 0 "cell_ptr")))
      (%gen-nvvm-mbarrier-init-shared builder module cell-ptr wg-size)
      (llvm-build-br builder merge-bb))
    (llvm-position-builder-at-end builder merge-bb)
    (%ptx-barrier builder module)
    (values cell-val nil)))

(defmethod generate-node-ir ((node semantic-spirv-async-copy) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136 (Chapter 1, SPV): one collective OpGroupAsyncCopy of a contiguous run,
   SLM tile (addrspace 3) <- global source (addrspace 1).  We reuse each aref's 3rd
   return value (the element address) as the copy pointers, load the incoming event from
   the barrier's slot, emit the copy (chaining), and store the resulting event back so a
   later OpGroupWaitEvents covers it."
  (multiple-value-bind (dv di dst-ptr)
      (generate-node-ir (semantic-spirv-async-copy-dst-aref-node node) builder module var-env
                        di-builder di-scope location-map)
    (declare (ignore dv di))
    (multiple-value-bind (sv si src-ptr)
        (generate-node-ir (semantic-spirv-async-copy-src-aref-node node) builder module var-env
                          di-builder di-scope location-map)
      (declare (ignore sv si))
      (unless (and dst-ptr src-ptr)
        (error "%spirv-async-copy: aref did not yield an element pointer (dst ~A src ~A)"
               dst-ptr src-ptr))
      (let* ((num-i64     (generate-node-ir (semantic-spirv-async-copy-num-node node) builder module var-env
                                            di-builder di-scope location-map))
             (barrier-int (generate-node-ir (semantic-spirv-async-copy-barrier-node node) builder module var-env
                                            di-builder di-scope location-map))
             (ev-type     (%spirv-event-type module))
             (slot        (llvm-build-int-to-ptr builder barrier-int
                                                 (llvm-pointer-type (llvm-int8-type) 0) "evt_slot"))
             (ev-in       (llvm-build-load2 builder ev-type slot "evt_in"))
             (ev-out      (%gen-spirv-async-work-group-copy
                           builder module dst-ptr src-ptr num-i64 ev-in
                           (semantic-spirv-async-copy-elem-type node))))
        (llvm-build-store builder ev-out slot)
        (values nil nil)))))

(defmethod generate-node-ir ((node semantic-spirv-group-wait) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136 (Chapter 1, SPV): (await bar) -> OpGroupWaitEvents on the barrier's
   chained event.  wait_group_events takes a generic (addrspace 4) pointer to the event
   list, so we addrspacecast the event slot before the call."
  (let* ((barrier-int (generate-node-ir (semantic-spirv-group-wait-barrier-node node) builder module var-env
                                        di-builder di-scope location-map))
         (slot        (llvm-build-int-to-ptr builder barrier-int
                                             (llvm-pointer-type (llvm-int8-type) 0) "evt_slot"))
         (gen         (llvm-build-addrspace-cast builder slot
                                                 (llvm-pointer-type (llvm-int8-type) 4) "evt_gen")))
    (%gen-spirv-wait-group-events builder module gen)
    (values (llvm-const-int (llvm-int64-type) 0 nil) nil)))

(defmethod generate-node-ir ((node semantic-cp-async-copy-elem) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136 (Chapter 1): one non-blocking cp.async of a single element,
   SLM tile (addrspace 3) <- global source (addrspace 1).  We generate both aref
   nodes and reuse their 3rd return value (the element address / l-value); the
   loaded r-values are dead and get DCE'd by opt."
  (multiple-value-bind (dst-v dst-ign dst-ptr)
      (generate-node-ir (semantic-cp-async-copy-elem-dst-aref-node node) builder module var-env
                        di-builder di-scope location-map)
    (declare (ignore dst-v dst-ign))
    (multiple-value-bind (src-v src-ign src-ptr)
        (generate-node-ir (semantic-cp-async-copy-elem-src-aref-node node) builder module var-env
                          di-builder di-scope location-map)
      (declare (ignore src-v src-ign))
      (unless (and dst-ptr src-ptr)
        (error "%cp-async-copy-elem: aref did not yield an element pointer (dst ~A src ~A)"
               dst-ptr src-ptr))
      (%gen-nvvm-cp-async-elem builder module dst-ptr src-ptr
                               (semantic-cp-async-copy-elem-elem-bytes node))
      (values nil nil))))

(defmethod generate-node-ir ((node semantic-cp-async-commit) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136 (Chapter 1): close the current async-copy group (cp.async.commit_group)."
  (declare (ignore var-env di-builder di-scope location-map))
  (%gen-nvvm-cp-async-commit-group builder module)
  (values nil nil))

(defmethod generate-node-ir ((node semantic-nvvm-cp-async-tile-copy) builder module var-env
                              di-builder di-scope location-map)
  "Phase B.1 NVPTX: emit cp.async.ca.shared.global + mbarrier.arrive.noinc.
   NOTE: superseded by the cooperative %cp-async-copy-elem path (Endeavor 136);
   retained for reference but no longer produced by the analyzer."
  (let* ((src-node     (semantic-nvvm-cp-async-tile-copy-src-node node))
         (tile-node    (semantic-nvvm-cp-async-tile-copy-tile-node node))
         (origin-node  (first (semantic-nvvm-cp-async-tile-copy-origin-nodes node)))
         (barrier-node (semantic-nvvm-cp-async-tile-copy-barrier-node node))
         (src-val      (generate-node-ir src-node builder module var-env
                                         di-builder di-scope location-map))
         (tile-val     (generate-node-ir tile-node builder module var-env
                                         di-builder di-scope location-map))
         (barrier-val  (if barrier-node
                           (generate-node-ir barrier-node builder module var-env
                                             di-builder di-scope location-map)
                           nil))
         (origin-raw   (generate-node-ir origin-node builder module var-env
                                         di-builder di-scope location-map))
         (elem-type    (%vector-elem-type (semantic-node-type tile-node)))
         (elem-bytes   (case elem-type
                         ((int uint float) 4)
                         ((long ulong double) 8)
                         (t (error "nvvm cp.async: unsupported element type ~S (need 4 or 8 bytes)"
                                   elem-type))))
         (src-parent   (llvm-build-extract-value builder src-val 0 "src_parent"))
         (src-base     (llvm-build-extract-value builder src-parent 0 "src_base"))
         (tile-parent  (llvm-build-extract-value builder tile-val 0 "tile_parent"))
         (tile-base    (llvm-build-extract-value builder tile-parent 0 "tile_base"))
         (i32-type     (llvm-int32-type))
         (i64-type     (llvm-int64-type))
         (elem-bytes-v (llvm-const-int i64-type elem-bytes nil))
         (tid-i32      (%gen-nvvm-read-tid-x builder module))
         (tid-i64      (llvm-build-sext builder tid-i32 i64-type "tid_i64"))
         (origin-i64   (llvm-build-sext builder origin-raw i64-type "origin_i64"))
         (src-flat     (llvm-build-add builder origin-i64 tid-i64 "src_flat"))
         (src-byte-off (llvm-build-mul builder src-flat elem-bytes-v "src_byte_off"))
         (src-elt-ptr  (let ((indices (cffi:foreign-alloc :pointer :count 1)))
                         (setf (cffi:mem-aref indices :pointer 0) src-byte-off)
                         (llvm-build-in-bounds-gep2
                          builder (llvm-int8-type) src-base indices 1 "src_elt_ptr")))
         (tile-byte-off (llvm-build-mul builder tid-i64 elem-bytes-v "tile_byte_off"))
         (tile-elt-ptr  (let ((indices (cffi:foreign-alloc :pointer :count 1)))
                          (setf (cffi:mem-aref indices :pointer 0) tile-byte-off)
                          (llvm-build-in-bounds-gep2
                           builder (llvm-int8-type) tile-base indices 1 "tile_elt_ptr"))))
    (declare (ignore i32-type))
    (%gen-nvvm-cp-async-elem builder module tile-elt-ptr src-elt-ptr elem-bytes)
    (if barrier-val
        (let* ((barrier-storage (llvm-build-extract-value builder barrier-val 0 "barrier_storage"))
               (barrier-ptr     (llvm-build-extract-value builder barrier-storage 0 "barrier_ptr")))
          (%gen-nvvm-cp-async-mbarrier-arrive-noinc-shared builder module barrier-ptr))
        (error "load-tile-at missing barrier-node!"))
    (values (llvm-const-int i64-type 0 nil) nil)))

(defmethod generate-node-ir ((node semantic-nvvm-cp-async-wait) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 136/138: (await barrier) lowers to cp.async.wait_group(N).  N=0 for a plain
   :linear barrier (wait for every committed group).  For a :linear RING, N=(ring-count-1)*
   arrivals keeps the newest N groups in flight — the software-pipeline overlap (Endeavor 138).
   The barrier object is not needed for the commit_group idiom, so it is ignored here."
  (declare (ignore var-env di-builder di-scope location-map))
  (%gen-nvvm-cp-async-wait-group builder module
                                 (max 0 (semantic-nvvm-cp-async-wait-group-count node)))
  (values (llvm-const-int (llvm-int64-type) 0 nil) nil))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 217 F-217-2 -- the count-correct cp.async ring await (codegen)
;;;; See tests/spec/217-swizzle/swizzle.md (F-217-2).
;;;; ----------------------------------------------------------------------

(defun %217-ring-counter (builder ring)
  "F-217-2: the i32 alloca counting RING's committed-not-yet-awaited groups in the current function --
   created on first use at the top of the entry block and zeroed there (mem2reg makes it a register)."
  (or (gethash ring *217-ring-counters*)
      (let* ((here  (llvm-get-insert-block builder))
             (fn    (llvm-get-basic-block-parent here))
             (entry (crisp.llvm-bindings::llvm-get-entry-basic-block fn))
             (first (crisp.llvm-bindings::llvm-get-first-instruction entry))
             (i32   (llvm-int32-type)))
        (if (and first (not (cffi:null-pointer-p first)))
            (crisp.llvm-bindings::llvm-position-builder-before builder first)
            (llvm-position-builder-at-end builder entry))
        (let ((a (llvm-build-alloca builder i32 (format nil "ring_pending_~(~a~)" ring))))
          (llvm-build-store builder (llvm-const-int i32 0 0) a)
          (llvm-position-builder-at-end builder here)
          (log:debug "F-217-2: pending-group counter for ring ~S" ring)
          (setf (gethash ring *217-ring-counters*) a)))))

(defun %217-emit-counted-wait (builder module ring arrivals depth)
  "F-217-2: the count-correct await.  NEWER = pending - ARRIVALS is how many of RING's groups were committed
   after the stage being awaited; wait for the largest multiple of ARRIVALS, at most DEPTH, not above NEWER
   (wait_group takes an immediate, hence the compare chain: DEPTH, DEPTH - ARRIVALS, ..., then 0).  The
   stage is then retired: pending = max(NEWER, 0)."
  (let* ((i32     (llvm-int32-type))
         (zero    (llvm-const-int i32 0 0))
         (ctr     (%217-ring-counter builder ring))
         (d       (llvm-build-load2 builder i32 ctr "ring_pending"))
         (newer   (llvm-build-sub builder d (llvm-const-int i32 arrivals 0) "ring_newer"))
         (fn      (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (done    (llvm-append-basic-block fn "ring_wait_done"))
         (steps   (loop for k from depth above 0 by (max 1 arrivals) collect k)))
    (log:debug "F-217-2: counted await on ring ~S: waits ~{~a~^, ~}, 0" ring steps)
    (dolist (k steps)
      (let ((wait-bb (llvm-append-basic-block fn (format nil "ring_wait_~d" k)))
            (next-bb (llvm-append-basic-block fn (format nil "ring_wait_lt~d" k))))
        (llvm-build-cond-br builder
                            (llvm-build-icmp builder +llvm-int-sge+ newer (llvm-const-int i32 k 0) "ring_ge")
                            wait-bb next-bb)
        (llvm-position-builder-at-end builder wait-bb)
        (%gen-nvvm-cp-async-wait-group builder module k)
        (llvm-build-br builder done)
        (llvm-position-builder-at-end builder next-bb)))
    (%gen-nvvm-cp-async-wait-group builder module 0)
    (llvm-build-br builder done)
    (llvm-position-builder-at-end builder done)
    (llvm-build-store builder
                      (crisp.llvm-bindings::llvm-build-select builder (llvm-build-icmp builder +llvm-int-sgt+ newer zero "ring_pos")
                                         newer zero "ring_retired")
                      ctr)))

(defmethod generate-node-ir :around ((node semantic-cp-async-commit) builder module var-env
                                     di-builder di-scope location-map)
  "F-217-2: a commit that closes a :linear ring's load also counts one group on the ring's counter."
  (declare (ignore module var-env di-builder di-scope location-map))
  (multiple-value-prog1 (call-next-method)
    (let ((ring (gethash node *217-commit-ring-of*)))
      (when (and ring *217-count-await* *217-ring-counters*)
        (let* ((i32 (llvm-int32-type))
               (ctr (%217-ring-counter builder ring))
               (d   (llvm-build-load2 builder i32 ctr "ring_pending")))
          (llvm-build-store builder (llvm-build-add builder d (llvm-const-int i32 1 0) "ring_pending_inc")
                            ctr))))))

(defmethod generate-node-ir :around ((node semantic-nvvm-cp-async-wait) builder module var-env
                                     di-builder di-scope location-map)
  "F-217-2: a tagged :linear ring await emits the count-correct wait (%217-emit-counted-wait); any other
   cp.async await keeps its static wait_group."
  (declare (ignore var-env di-builder di-scope location-map))
  (let ((info (gethash node *217-await-ring-of*)))
    (if (and info *217-count-await* *217-ring-counters*)
        (destructuring-bind (ring arrivals depth) info
          (%217-emit-counted-wait builder module ring arrivals depth)
          (values (llvm-const-int (llvm-int64-type) 0 nil) nil))
        (call-next-method))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 198 -- a wide :128b TMA load issues one copy per box
;;;; See tests/spec/198-wgmma-transb/wgmma-transb.md.
;;;; ----------------------------------------------------------------------

(defvar *198-current-tma-split* nil
  "Endeavour 198.  Bound by the :around method on semantic-nvvm-tma-tile-copy to that node's split
   plist, read by %gen-nvvm-tma-bulk-tensor-g2s-2d.")

(defmethod generate-node-ir :around ((node semantic-nvvm-tma-tile-copy) builder module var-env
                                     di-builder di-scope location-map)
  "Endeavour 198: expose this copy's box split to %gen-nvvm-tma-bulk-tensor-g2s-2d."
  (declare (ignore builder module var-env di-builder di-scope location-map))
  (let ((*198-current-tma-split* (gethash node *198-tma-copy-split*)))
    (call-next-method)))

(defmethod generate-node-ir ((node semantic-nvvm-tma-tile-copy) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 137 + 140 + 152 — one bulk TMA copy issued by a single elected leader.
   Leader = laneid==0 (the producer warp's lane 0) inside a warp-spec role block, else global
   tid==0.

   Endeavor 152 splits the guard when the copy is a MULTICAST.  `expect_tx` announces the bytes
   a workgroup EXPECTS TO RECEIVE, so every destination workgroup must run it on its own
   mbarrier; only the leader WORKGROUP (ctarank 0) issues the copy that serves them all.
   Keeping both inside one guard -- correct for an ordinary per-workgroup load -- would leave
   every non-issuing workgroup waiting on a barrier that was never told to expect anything."
  (multiple-value-bind (dv di dst-ptr)
      (generate-node-ir (semantic-nvvm-tma-tile-copy-dst-aref-node node) builder module var-env
                        di-builder di-scope location-map)
    (declare (ignore dv di))
    (multiple-value-bind (sv si src-ptr)
        (generate-node-ir (semantic-nvvm-tma-tile-copy-src-aref-node node) builder module var-env
                          di-builder di-scope location-map)
      (declare (ignore sv si))
      (unless (and dst-ptr src-ptr)
        (error "nvvm-tma-tile-copy: aref did not yield an element pointer (dst ~A src ~A)" dst-ptr src-ptr))
      (let* ((i32-type   (llvm-int32-type))
             (ptr-as3    (llvm-pointer-type (llvm-int8-type) 3))
             (ptr-gen    (llvm-pointer-type (llvm-int8-type) 0))
             (ptr-glob   (llvm-pointer-type (llvm-int8-type) 1))
             (desc-ptr   (%tma-lookup-descriptor-ptr builder var-env
                          (semantic-nvvm-tma-tile-copy-src-name node) ptr-glob))
             (tmap-ptr   (llvm-build-addrspace-cast builder (or desc-ptr src-ptr) ptr-gen "tma_map"))
             (barrier-i  (generate-node-ir (semantic-nvvm-tma-tile-copy-barrier-node node) builder module var-env
                                           di-builder di-scope location-map))
             (mbar-ptr   (llvm-build-int-to-ptr builder barrier-i ptr-as3 "tma_mbar"))
             (coord-vals (loop for cn in (semantic-nvvm-tma-tile-copy-coord-nodes node)
                               collect (%coerce-to-i32 builder
                                          (generate-node-ir cn builder module var-env
                                                             di-builder di-scope location-map))))
             (coord0     (or (second coord-vals) (llvm-const-int i32-type 0 nil)))
             (coord1     (or (first coord-vals)  (llvm-const-int i32-type 0 nil)))
             (mc-plan    (gethash node *tma-copy-multicast*))
             (mc-extent  (and mc-plan (getf mc-plan :extent)))
             (ws-leader  (gethash node *tma-copy-ws-leader*))
             (is-leader  (if ws-leader
                             (llvm-build-icmp builder +llvm-int-eq+
                                (%ptx-read-warp-sreg builder module "laneid")
                                (llvm-const-int i32-type 0 nil) "is_lane0")
                             (let* ((tid-x (%gen-nvvm-read-tid-x builder module))
                                    (tid-y (%gen-nvvm-read-tid-y builder module))
                                    (tid-z (%gen-nvvm-read-tid-z builder module))
                                    (tid-sum (llvm-build-add builder (llvm-build-add builder tid-x tid-y "txy") tid-z "txyz")))
                               (llvm-build-icmp builder +llvm-int-eq+ tid-sum
                                  (llvm-const-int i32-type 0 nil) "is_tid_0"))))
             (issue-bb   (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "tma_issue"))
             (cont-bb    (llvm-append-basic-block (llvm-get-basic-block-parent (llvm-get-insert-block builder)) "tma_cont")))
        (llvm-build-cond-br builder is-leader issue-bb cont-bb)
        (llvm-position-builder-at-end builder issue-bb)
        ;; expect_tx: EVERY workgroup, on its own mbarrier -- including the ones that will not
        ;; issue the multicast, because they are still receiving the bytes.
        (let* ((len-val   (generate-node-ir (semantic-nvvm-tma-tile-copy-tile-length-node node) builder module var-env
                                            di-builder di-scope location-map))
               (elem-b    (semantic-nvvm-tma-tile-copy-elem-bytes node))
               (len-i32   (%coerce-to-i32 builder len-val))
               (tx-bytes  (llvm-build-mul builder len-i32 (llvm-const-int i32-type elem-b nil) "tma_tx_bytes"))
               (mbar-addr (llvm-build-ptr-to-int builder mbar-ptr i32-type "mbar_addr")))
          (%gen-nvvm-mbarrier-arrive-expect-tx builder mbar-addr tx-bytes))
        (cond
          (mc-extent
           ;; Multicast: exactly ONE workgroup per group issues.  Which workgroup, and which
           ;; peers receive, both depend on the group's shape -- see %multicast-axis-plan.
           (let* ((parent    (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
                  ;; Leader predicate is built in the CURRENT block, before the branch.
                  ;; Step 11 REVERTED, and deliberately kept reachable.  Rotating the issuing
                  ;; duty across the group was MEASURED on an H100 and did not recover the
                  ;; multicast tax: clu2 +mc went 0.92x -> 0.88x at 2048 and 0.94x -> 0.91x at
                  ;; 4096, while the no-multicast controls reproduced within 1-2%.  So rotation
                  ;; costs (the predicate stops being loop-invariant) and buys nothing, which
                  ;; falsifies the hypothesis that the tax was single-issuer serialisation.
                  ;;
                  ;; %gen-multicast-leader-pred still IMPLEMENTS rotation and is exercised by
                  ;; passing a rotation source; omitting it selects the static leader, which is
                  ;; what measurement says to use.  The capability is kept because the hypothesis
                  ;; may yet be right for a DIFFERENT kernel -- one whose producer really is the
                  ;; bottleneck -- and rebuilding it from scratch would be wasteful.
                  (is-mc-leader (%gen-multicast-leader-pred builder module mc-plan))
                  (mc-bb     (llvm-append-basic-block parent "tma_mcast_issue"))
                  (mc-cont   (llvm-append-basic-block parent "tma_mcast_cont")))
             (log:info "TMA copy: multicast group axes ~a of cluster ~a (serves ~a workgroups, pattern ~x)"
                       (getf mc-plan :group-axes) (getf mc-plan :dims)
                       (getf mc-plan :extent) (getf mc-plan :pattern))
             (llvm-build-cond-br builder is-mc-leader mc-bb mc-cont)
             (llvm-position-builder-at-end builder mc-bb)
             ;; Mask is built INSIDE mc-bb -- the builder is positioned there, so the sreg
             ;; reads and the shift land on the issuing path only.
             (%gen-nvvm-tma-bulk-tensor-g2s-2d builder module dst-ptr mbar-ptr tmap-ptr coord0 coord1
                                               (%gen-multicast-mask-value builder module mc-plan) t)
             (llvm-build-br builder mc-cont)
             (llvm-position-builder-at-end builder mc-cont)))
          (t
           (%gen-nvvm-tma-bulk-tensor-g2s-2d builder module dst-ptr mbar-ptr tmap-ptr coord0 coord1)))
        (llvm-build-br builder cont-bb)
        (llvm-position-builder-at-end builder cont-bb)
        (values nil nil)))))

;;; BUG 156: a ring await keeps ONE PHASE BIT PER SLOT.  An mbarrier flips its phase once per completion,
;;; independently of the other slots, so one bit per slot is the hardware's own state whatever order the
;;; slots are visited in.  The old per-site visit counter (lap = visit div R) assumed slot = visit mod R,
;;; which broke when the kernel's index restarts every tile ((mod grid-k R), steps-per-tile not a
;;; multiple of R).  For slots visited in order the bit equals lap mod 2.
(defun %156-await-slot (builder module var-env di-builder di-scope location-map barrier-i base-node)
  "BUG 156: the i32 slot index of a ring await.  BARRIER-I is the slot's mbarrier address (i64, which
   ring-get built as base + slot*8); BASE-NODE is the ring's analyzed base, or NIL for a plain
   (non-ring) barrier, whose slot is 0."
  (let ((i32 (llvm-int32-type))
        (i64 (llvm-int64-type)))
    (if (null base-node)
        (llvm-const-int i32 0 nil)
        (let* ((base (generate-node-ir base-node builder module var-env di-builder di-scope location-map))
               (diff (llvm-build-sub builder barrier-i base "ws_slot_bytes"))
               (idx  (crisp.llvm-bindings::llvm-build-l-shr builder diff (llvm-const-int i64 3 nil) "ws_slot64")))
          (llvm-build-trunc builder idx i32 "ws_slot")))))

(defmethod generate-node-ir ((node semantic-nvvm-tma-wait) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 137/2d + 139/step4 — (await bar) for a :block TMA barrier.
   BUG 156: the warp-spec await keeps ONE PHASE BIT PER SLOT in an entry-block i32 mask: the phase
   is init XOR ((mask >> slot) & 1), and after the wait the slot's bit flips.  This is the
   mbarrier's own state whatever order the kernel visits the slots in (the old per-site visit
   counter assumed slot = visit mod ring-count)."
  (let* ((i32-type  (llvm-int32-type))
         (ptr-as3   (llvm-pointer-type (llvm-int8-type) 3))
         (barrier-i (generate-node-ir (semantic-nvvm-tma-wait-barrier-node node) builder module var-env
                                      di-builder di-scope location-map))
         (mbar-ptr  (llvm-build-int-to-ptr builder barrier-i ptr-as3 "tma_mbar"))
         (mbar-addr (llvm-build-ptr-to-int builder mbar-ptr i32-type "mbar_addr"))
         (load-cnt  (max 1 (semantic-nvvm-tma-wait-load-count node)))
         (ws-phase  (semantic-nvvm-tma-wait-phase node))
         (parent    (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (wait-bb   (llvm-append-basic-block parent "tma_wait"))
         (exit-bb   (llvm-append-basic-block parent "tma_wait_done")))
    (when ws-phase
      ;; ---- Endeavor 139 flipping parity; BUG 156 per-slot phase bits ----------
      ;; NO workgroup bar.sync (only one role's warps reach here) and NO re-init.
      (let* ((is-list  (consp ws-phase))
             (init     (if is-list (first ws-phase) ws-phase))
             (ctr nil) (mask nil) (bit nil)
             (parity
              (if (not is-list)
                  ;; Legacy constant parity.
                  (llvm-const-int i32-type init nil)
                  ;; Entry-block mask (persists across loop iterations): alloca + init-store
                  ;; hoisted before the entry block's terminator.
                  (let* ((saved (llvm-get-insert-block builder))
                         (entry (crisp.llvm-bindings::llvm-get-entry-basic-block parent))
                         (term  (llvm-get-basic-block-terminator entry)))
                    (if (cffi:null-pointer-p term)
                        (llvm-position-builder-at-end builder entry)
                        (crisp.llvm-bindings::llvm-position-builder-before builder term))
                    (setf ctr (llvm-build-alloca builder i32-type "ws_phase_bits"))
                    (llvm-build-store builder (llvm-const-int i32-type 0 nil) ctr)
                    (llvm-position-builder-at-end builder saved)
                    (let* ((slot (%156-await-slot builder module var-env di-builder di-scope location-map
                                                  barrier-i (third ws-phase)))
                           (m    (llvm-build-load2 builder i32-type ctr "ws_bits"))
                           (sh   (crisp.llvm-bindings::llvm-build-l-shr builder m slot "ws_bits_sh"))
                           (b    (crisp.llvm-bindings::llvm-build-and builder sh (llvm-const-int i32-type 1 nil) "ws_lap")))
                      (setf mask m
                            bit  (crisp.llvm-bindings::llvm-build-shl builder (llvm-const-int i32-type 1 nil) slot "ws_slot_bit"))
                      ;; parity = init XOR lap; init is a compile-time 0/1.
                      (if (zerop init)
                          b
                          (crisp.llvm-bindings::llvm-build-xor builder b (llvm-const-int i32-type 1 nil) "ws_parity")))))))
        (log:debug "BUG 156 await codegen: ~:[constant parity ~a~;per-slot phase bits, init ~a~]"
                   is-list init)
        (llvm-build-br builder wait-bb)
        (llvm-position-builder-at-end builder wait-bb)
        (let* ((complete (%gen-nvvm-mbarrier-try-wait-parity builder mbar-addr parity))
               (done     (llvm-build-icmp builder +llvm-int-ne+ complete (llvm-const-int i32-type 0 nil) "ws_done")))
          (llvm-build-cond-br builder done exit-bb wait-bb))
        (llvm-position-builder-at-end builder exit-bb)
        ;; Flip the slot's phase bit for its next visit (list path only).
        (when is-list
          (llvm-build-store builder (crisp.llvm-bindings::llvm-build-xor builder mask bit "ws_bits_next") ctr))
        (return-from generate-node-ir (values (llvm-const-int (llvm-int64-type) 0 nil) nil))))
    ;; ---- 138 path (unchanged): try_wait.parity(0) + bar.sync + re-init --------
    (llvm-build-br builder wait-bb)
    (llvm-position-builder-at-end builder wait-bb)
    (let* ((complete (%gen-nvvm-mbarrier-try-wait-parity builder mbar-addr (llvm-const-int i32-type 0 nil)))
           (done     (llvm-build-icmp builder +llvm-int-ne+ complete (llvm-const-int i32-type 0 nil) "tma_done")))
      (llvm-build-cond-br builder done exit-bb wait-bb))
    (llvm-position-builder-at-end builder exit-bb)
    (%ptx-barrier builder module)
    (let* ((tid-x   (%gen-nvvm-read-tid-x builder module))
           (tid-y   (%gen-nvvm-read-tid-y builder module))
           (tid-z   (%gen-nvvm-read-tid-z builder module))
           (tid-sum (llvm-build-add builder (llvm-build-add builder tid-x tid-y "rtxy") tid-z "rtxyz"))
           (is-zero (llvm-build-icmp builder +llvm-int-eq+ tid-sum (llvm-const-int i32-type 0 nil) "reinit_tid0"))
           (reinit-bb (llvm-append-basic-block parent "tma_reinit"))
           (cont-bb   (llvm-append-basic-block parent "tma_reinit_cont")))
      (llvm-build-cond-br builder is-zero reinit-bb cont-bb)
      (llvm-position-builder-at-end builder reinit-bb)
      (%gen-nvvm-mbarrier-init-shared builder module mbar-ptr (llvm-const-int i32-type load-cnt nil))
      (%gen-nvvm-fence-proxy-async-shared builder)
      (llvm-build-br builder cont-bb)
      (llvm-position-builder-at-end builder cont-bb)
      (%ptx-barrier builder module))
    (values (llvm-const-int (llvm-int64-type) 0 nil) nil)))

(defmethod generate-node-ir ((node semantic-signal) builder module var-env
                              di-builder di-scope location-map)
  "Endeavor 139 -- (signal (ring-get empty slot)): a leader-guarded mbarrier.arrive on the slot's
   mbarrier, releasing it to the producer.  One thread per warp (lane 0) arrives, so the arrival
   count matches :arrivals.

   Endeavor 152 -- when the barrier is :mode :cluster the arrive is REMOTE and ALL-TO-ALL: this
   workgroup arrives on EVERY workgroup's copy of the barrier, its own included, via mapa.  That
   mirrors CUTLASS, and it is why the init count is scaled by the group extent: with N peers each
   contributing A arrivals, the barrier must expect N*A.

   Endeavour 209 (F-209-4) -- every lane first executes fence.acq_rel.cta.  The leader's arrive is a
   release of the LEADER's accesses only; the fence orders the whole warp's reads of the slot before
   it, so the producer cannot refill a slot that 31 lanes are still reading.

   F-209-9 -- the scope is cta even for a :cluster barrier.  The reads being ordered are all of this
   workgroup's OWN shared memory (a multicast fill writes each peer's local copy), so cta scope covers
   them; the cross-workgroup hand-off is the remote arrive itself, the same
   mbarrier.arrive.shared::cluster CUTLASS's ClusterBarrier::arrive uses (with no fence at all).
   fence.acq_rel.cluster bought nothing measurable and cost sec3 multicast 39-45% on H100."
  (let* ((i32-type  (llvm-int32-type))
         (ptr-as3   (llvm-pointer-type (llvm-int8-type) 3))
         (barrier-i (generate-node-ir (semantic-signal-barrier-node node) builder module var-env
                                      di-builder di-scope location-map))
         (mbar-ptr  (llvm-build-int-to-ptr builder barrier-i ptr-as3 "sig_mbar"))
         (extent    (gethash node *signal-cluster-extent*)))
    (log:debug "signal: fence.acq_rel.cta on all lanes before the lane-0 arrive (cluster extent ~A)"
               extent)
    (%gen-nvvm-fence-acq-rel builder "cta")
    (let* ((lane      (%ptx-read-warp-sreg builder module "laneid"))
           (is-leader (llvm-build-icmp builder +llvm-int-eq+ lane (llvm-const-int i32-type 0 nil) "sig_leader"))
           (parent    (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
           (arrive-bb (llvm-append-basic-block parent "sig_arrive"))
           (cont-bb   (llvm-append-basic-block parent "sig_cont")))
      (llvm-build-cond-br builder is-leader arrive-bb cont-bb)
      (llvm-position-builder-at-end builder arrive-bb)
      (cond
        ((and extent (> extent 1))
         (let ((addr (llvm-build-ptr-to-int builder mbar-ptr i32-type "sig_mbar_addr")))
           (dotimes (r extent)
             (let* ((rank (llvm-const-int i32-type r nil))
                    (peer (%gen-nvvm-mapa-shared-cluster builder addr rank)))
               (%gen-nvvm-mbarrier-arrive-cluster builder peer)))))
        (t
         (%gen-nvvm-mbarrier-arrive-shared builder module mbar-ptr)))
      (llvm-build-br builder cont-bb)
      (llvm-position-builder-at-end builder cont-bb)
      (values (llvm-const-int (llvm-int64-type) 0 nil) nil))))

(defmethod generate-node-ir ((node semantic-make-c-handle) builder module var-env di-builder di-scope location-map)
  "Allocate a local slot (alloca) typed by the held pointer type; the value is
   the slot's address (an addrspace-0 pointer)."
  (declare (ignore var-env di-builder di-scope location-map))
  (let ((held-llvm (crisp-type-to-llvm-type (semantic-make-c-handle-held-type node) module)))
    (crisp.llvm-bindings::llvm-build-alloca builder held-llvm "c_handle_slot")))

(defmethod generate-node-ir ((node semantic-get-pointer) builder module var-env di-builder di-scope location-map)
  "Load the held pointer out of a c-handle slot."
  (let ((held-llvm   (crisp-type-to-llvm-type (semantic-get-pointer-type node) module))
        (handle-val  (generate-node-ir (semantic-get-pointer-handle-node node)
                                       builder module var-env di-builder di-scope location-map)))
    (crisp.llvm-bindings::llvm-build-load2 builder held-llvm handle-val "c_handle_load")))


(defmethod generate-node-ir ((node semantic-values) builder module var-env
                             di-builder di-scope location-map)
  "Pack the value-nodes into a multi-value LLVM aggregate (get-llvm-return-type +
   insertvalue), exactly like a multi-return function's result — the let mvb path then
   extract-values each field.  Modeled on the semantic-truncate codegen."
  (let* ((type-spec   (semantic-values-type node))
         (struct-type (get-llvm-return-type module type-spec))
         (agg         (llvm-get-undef struct-type)))
    (loop for vn in (semantic-values-value-nodes node)
          for i from 0
          do (let ((v (generate-node-ir vn builder module var-env di-builder di-scope location-map)))
               (setf agg (llvm-build-insert-value builder agg v i (format nil "mv_~d" i)))))
    (values agg nil)))


(defun %coop-type (elem-llvm rows cols use)
  "Dispatches to %coop-type-impl on the active lowering.  Kept as a plain function with its
   original signature so no call site changes."
  (%coop-type-impl *mma-lowering* elem-llvm rows cols use))

(defun %coop-call (builder module name ret-type param-types arg-vals)
  "Declare (once) NAME : RET-TYPE(PARAM-TYPES…) and build a call with ARG-VALS."
  (let ((np (length param-types)) (na (length arg-vals)))
    (cffi:with-foreign-objects ((ptypes :pointer (max 1 np)) (args :pointer (max 1 na)))
      (loop for i from 0 for ty in param-types do (setf (cffi:mem-aref ptypes :pointer i) ty))
      (loop for i from 0 for v in arg-vals do (setf (cffi:mem-aref args :pointer i) v))
      (let* ((fnty (crisp.llvm-bindings::llvm-function-type ret-type ptypes np nil))
             (existing (crisp.llvm-bindings::llvm-get-named-function module name))
             (fn (if (cffi:null-pointer-p existing)
                     (crisp.llvm-bindings::llvm-add-function module name fnty)
                     existing)))
        (crisp.llvm-bindings::llvm-build-call2 builder fnty fn args na "")))))

(defun %coop-ptr-type (&optional (as 1))
  "ptr addrspace(AS) — memory pointer for coop load/store (global=1, SLM/local=3)."
  (crisp.llvm-bindings::llvm-pointer-type (crisp.llvm-bindings::llvm-int8-type) as))

(defun %ptr-as (ptr-val)
  "The address space of a pointer VALUE (global=1, SLM=3)."
  (crisp.llvm-bindings::llvm-get-pointer-address-space (crisp.llvm-bindings::llvm-type-of ptr-val)))


(defun %coop-tensor-ptr+stride (builder tensor-val orow ocol layout &optional elem-llvm)
  "Dispatches to %coop-tensor-ptr+stride-impl on the active lowering.  Kept as a plain function with its
   original signature so no call site changes."
  (%coop-tensor-ptr+stride-impl *mma-lowering* builder tensor-val orow ocol layout elem-llvm))


(defun %coop-store (builder module tensor-val matrix-val orow ocol elem-llvm rows cols use layout)
  "Dispatches to %coop-store-impl on the active lowering."
  (%coop-store-impl *mma-lowering* builder module tensor-val matrix-val orow ocol elem-llvm rows cols use layout))


(defun %coop-load (builder module tensor-val orow ocol elem-llvm rows cols use layout)
  "Dispatches to %coop-load-impl on the active lowering."
  (%coop-load-impl *mma-lowering* builder module tensor-val orow ocol elem-llvm rows cols use layout))


;;;; ============================================================================
;;;; Endeavour 155 — THE TILE ADDRESS WAS COMPUTED IN THE WRONG ELEMENT SIZE.
;;;;
;;;; %coop-tensor-ptr+stride turns a Crisp tensor plus a tile origin into the pointer a
;;;; cooperative-matrix load/store starts from.  It computed a FLAT ELEMENT INDEX correctly and
;;;; then indexed it with a hardcoded f32:
;;;;
;;;;     %coop_elem_ptr = getelementptr float, ptr addrspace(1) %coop_base, i64 %coop_flat
;;;;
;;;; On a 16-bit tensor that scales the offset by 4 bytes instead of 2, so every tile after the
;;;; first lands at TWICE its intended element offset.  The STRIDE operand is separate and was
;;;; already right, which is why the first tile of every kernel read perfectly and nothing looked
;;;; wrong until a K-loop ran more than one step.
;;;;
;;;; HOW IT WAS FOUND, because the arithmetic is the proof.  Filling A and B with all ones makes
;;;; the result equal the NUMBER OF CONTRACTED TERMS, so a partial contraction is readable
;;;; directly.  For an 8xK operand the tile at step k should start at element 16k but starts at
;;;; 32k; a tile whose last element (base + 7*K + 15) exceeds the allocation reads past the buffer
;;;; and contributes nothing:
;;;;
;;;;     K=16   bases 0                    1 of 1 in bounds   ->  16    measured 16   (correct)
;;;;     K=32   bases 0,32                 1 of 2             ->  16    measured 16
;;;;     K=64   bases 0,32,64,96           2 of 4             ->  32    measured 32
;;;;     K=128  bases 0,32,...,224         4 of 8             ->  64    measured 64
;;;;
;;;; All four predicted values match what the GPU produced, which is what makes this the cause
;;;; rather than a candidate.  It also explains why K=16 passed: a single step never needs a
;;;; second base.
;;;;
;;;; WHY IT SURVIVED EVERY EXISTING TEST.  Every kernel in the tree until now was f32, and for f32
;;;; the hardcoded type is the RIGHT one — the bug is exactly zero-cost at 32 bits.  It could not
;;;; be found by any amount of f32 testing, only by running a 16-bit kernel on hardware.  That is
;;;; the argument for rung 04 (on-metal fp16) rather than more compile-and-inspect rungs: the
;;;; emitted TYPES were already correct here, and the types are all a .spv-reading validator can
;;;; see.
;;;; ============================================================================

;; [superseded defun %coop-tensor-ptr+stride removed in consolidation -- a later copy in this file is the live one]


;;;; ============================================================================
;;;; Endeavour 155 — the 2D-BLOCK PREFETCH also described every surface as f32.
;;;;
;;;; %block-prefetch emitted Subgroup2DBlockPrefetchINTEL with a hardcoded ElementSize of 4 bytes
;;;; and a MemoryPitch of leading-dim * 4.  On a 16-bit tensor both are double the truth, so the
;;;; region handed to the driver is twice as wide as the data and runs off the end of the
;;;; allocation.
;;;;
;;;; A PREFETCH IS SUPPOSED TO BE HARMLESS -- its own docstring calls it "a fire-and-forget L1
;;;; cache hint... never changes data".  That is true of a VALID prefetch.  An invalid one is a
;;;; memory access like any other, and the benchmark kernel (which prefetches; the simple kernel
;;;; does not) is precisely the one that took a CONSTANT 500 ms at every problem size from 256 to
;;;; 8192 and returned garbage -- the signature of a GPU fault and reset rather than of slow work.
;;;; The simple fp16 kernel, same MMA path but no prefetch, ran in 3.5 MICROSECONDS.
;;;;
;;;; So the element type had to reach one more place.  Counting the layers this endeavour has now
;;;; threaded it through: the analyzer (Phase 1), the coop-matrix TYPE in codegen (Phase B), the
;;;; instruction SHAPE (Phase C), the tile ADDRESS (the getelementptr), the PREFETCH surface, and
;;;; on the host side the fill and the reference.  Each was invisible to the layer above it.
;;;; ============================================================================

;; [superseded defun %elem-llvm-bytes removed in consolidation -- a later copy in this file is the live one]
(defun %block-prefetch (builder module ptr stride-val rows cols &optional (elem-bytes 4))
  "Endeavor 142 (Phase B): emit Subgroup2DBlockPrefetchINTEL for an f32 ROWS x COLS block whose
   element origin is PTR (addrspace(1)), STRIDE-VAL the i64 leading dim in elements.  A fire-and-forget
   L1 cache hint — no result, never changes data (so it can be interleaved freely into the K-loop).
   ABI (verified against llvm-spirv --spirv-ext=+SPV_INTEL_2d_block_io -> OpSubgroup2DBlockPrefetchINTEL):
     void __spirv_Subgroup2DBlockPrefetchINTEL(i32 ElementSize, i32 BlockWidth, i32 BlockHeight,
       i32 BlockCount, ptr addrspace(N) SrcBase, i32 MemWidth, i32 MemHeight, i32 MemPitch, <2 x i32> Coord)
   The surface is described AS the block itself (origin PTR, MemW/H = block, Coord = <0,0>); the driver
   only needs a valid region to warm — the operand values are perf hints, not correctness."
  (let* ((i32   (crisp.llvm-bindings::llvm-int32-type))
         (i64   (crisp.llvm-bindings::llvm-int64-type))
         (as    (%ptr-as ptr))
         (v2i32 (crisp.llvm-bindings::llvm-vector-type i32 2))
         ;; MemoryPitch is in BYTES: leading-dim-elements * sizeof(element).
         ;; Endeavour 155: was sizeof(f32) unconditionally.  See header.
         (pitch-bytes (crisp.llvm-bindings::llvm-build-trunc
                       builder
                       (crisp.llvm-bindings::llvm-build-mul
                        builder stride-val (crisp.llvm-bindings::llvm-const-int i64 elem-bytes nil) "pf_pitch64")
                       i32 "pf_pitch")))
    (%coop-call builder module
                "__spirv_Subgroup2DBlockPrefetchINTEL"
                (crisp.llvm-bindings::llvm-void-type)
                (list i32 i32 i32 i32 (%coop-ptr-type as) i32 i32 i32 v2i32)
                (list (crisp.llvm-bindings::llvm-const-int i32 elem-bytes nil) ; ElementSize (bytes)
                      (crisp.llvm-bindings::llvm-const-int i32 cols nil)   ; BlockWidth  (cols)
                      (crisp.llvm-bindings::llvm-const-int i32 rows nil)   ; BlockHeight (rows)
                      (crisp.llvm-bindings::llvm-const-int i32 1 nil)      ; BlockCount
                      ptr                                                  ; SrcBasePointer
                      (crisp.llvm-bindings::llvm-const-int i32 cols nil)   ; MemoryWidth  (elements)
                      (crisp.llvm-bindings::llvm-const-int i32 rows nil)   ; MemoryHeight (rows)
                      pitch-bytes                                          ; MemoryPitch  (bytes)
                      (crisp.llvm-bindings::llvm-const-null v2i32)))))     ; Coordinate <0,0>

(defun %coop-fill (builder module init-val elem-llvm rows cols use)
  "Dispatches to %coop-fill-impl on the active lowering.  Kept as a plain function with its
   original signature so no call site changes."
  (%coop-fill-impl *mma-lowering* builder module init-val elem-llvm rows cols use))

;; src/codegen.lisp  (REPLACES generate-node-ir semantic-coop-op -- 156 Step 2:
;; :load/:store hand the tensor and unfolded origins to the lowering)
(defun %coop-var-storage (node name var-env)
  "The storage (alloca) of variable NAME in VAR-ENV, for a cooperative-matrix map; refuses when absent."
  (or (gethash name var-env)
      (error 'crisp-compiler-error
             :message (format nil "cooperative-matrix map: no storage found for variable ~a." name)
             :source-location (semantic-coop-op-source-location node))))

(defun %coop-emit-map-loop (node builder module rows cols use primary-ptr per-elem)
  "Emits a loop over every element of the cooperative matrix stored at PRIMARY-PTR, calling PER-ELEM
   with the element index (i64) inside the body.  Endeavour 155: the map loops extract SCALAR elements
   into f32 allocas (cm_elem / cm_prm / cm_adj), so a 16-bit matrix is refused rather than
   miscompiled.  Returns (values nil nil)."
  (unless (eq (%coop-node-elem node) 'float)
    (error 'crisp-compiler-error
           :message (format nil "cooperative-matrix elementwise map is only implemented for float (fp32) matrices; this one is ~a.  The map loop extracts scalar elements through f32 temporaries, which would silently truncate a ~:*~a matrix."
                            (%coop-node-elem node))
           :source-location (semantic-coop-op-source-location node)))
  (let* ((i32 (llvm-int32-type))
         (i64 (llvm-int64-type))
         (f32 (llvm-float-type))
         (coop-ty (%coop-type f32 rows cols use))
         (mat (llvm-build-load2 builder coop-ty primary-ptr "cm_map_mat"))
         (len (%coop-length builder module mat f32 rows cols use))
         (current-fn (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (i-alloca (llvm-build-alloca builder i32 "cm_i"))
         (check-block (llvm-append-basic-block current-fn "cm_check"))
         (body-block  (llvm-append-basic-block current-fn "cm_body"))
         (exit-block  (llvm-append-basic-block current-fn "cm_exit")))
    (llvm-build-store builder (llvm-const-int i32 0 0) i-alloca)
    (llvm-build-br builder check-block)
    (llvm-position-builder-at-end builder check-block)
    (let* ((i-val  (llvm-build-load2 builder i32 i-alloca "cm_i_v"))
           (cond-v (llvm-build-icmp builder +llvm-int-slt+ i-val len "cm_cond")))
      (llvm-build-cond-br builder cond-v body-block exit-block))
    (llvm-position-builder-at-end builder body-block)
    (let* ((i-val (llvm-build-load2 builder i32 i-alloca "cm_i_b"))
           (i-x   (llvm-build-sext builder i-val i64 "cm_i64")))
      (funcall per-elem i-x)
      (let* ((i-cur  (llvm-build-load2 builder i32 i-alloca "cm_i_c"))
             (i-next (llvm-build-add builder i-cur (llvm-const-int i32 1 0) "cm_i_n")))
        (llvm-build-store builder i-next i-alloca)))
    (unless (terminator-p (llvm-get-insert-block builder))
      (llvm-build-br builder check-block))
    (llvm-position-builder-at-end builder exit-block)
    (values nil nil)))

(defun %coop-map-ir (node builder module var-env di-builder di-scope location-map rows cols use)
  ":map -- rewrite every element of the target matrix in place: bind the element to the map's temp and
   store back the value of the body."
  (let* ((f32 (llvm-float-type))
         (tgt (%coop-var-storage node (semantic-coop-op-ty node) var-env))
         (temp-name (semantic-coop-op-tx node))
         (body-node (semantic-coop-op-tensor-node node))
         (t-alloca (llvm-build-alloca builder f32 "cm_elem")))
    (%coop-emit-map-loop node builder module rows cols use tgt
              (lambda (i-x)
                (let* ((ep   (%coop-access-chain builder module tgt i-x))
                       (elem (llvm-build-load2 builder f32 ep "cm_elem_v"))
                       (benv (alexandria:copy-hash-table var-env)))
                  (llvm-build-store builder elem t-alloca)
                  (setf (gethash temp-name benv) t-alloca)
                  (let ((res (generate-node-ir body-node builder module benv
                                               di-builder di-scope location-map)))
                    (llvm-build-store builder res ep)))))))

(defun %coop-map2-ir (node builder module var-env di-builder di-scope location-map rows cols use)
  ":map2 -- the two-matrix map (adjoint, primal): bind both elements to the map's temps and store the
   body's value back into the adjoint matrix."
  (let* ((f32 (llvm-float-type))
         (adj-ptr (%coop-var-storage node (semantic-coop-op-ty node) var-env))
         (prm-ptr (%coop-var-storage node (semantic-coop-op-tx node) var-env))
         (temps   (semantic-coop-op-layout node))
         (tp-name (first temps))
         (ta-name (second temps))
         (body-node (semantic-coop-op-tensor-node node))
         (tp-alloca (llvm-build-alloca builder f32 "cm_prm"))
         (ta-alloca (llvm-build-alloca builder f32 "cm_adj")))
    (%coop-emit-map-loop node builder module rows cols use adj-ptr
              (lambda (i-x)
                (let* ((ep-a (%coop-access-chain builder module adj-ptr i-x))
                       (ep-p (%coop-access-chain builder module prm-ptr i-x))
                       (v-a  (llvm-build-load2 builder f32 ep-a "cm_adj_v"))
                       (v-p  (llvm-build-load2 builder f32 ep-p "cm_prm_v"))
                       (benv (alexandria:copy-hash-table var-env)))
                  (llvm-build-store builder v-p tp-alloca)
                  (llvm-build-store builder v-a ta-alloca)
                  (setf (gethash tp-name benv) tp-alloca)
                  (setf (gethash ta-name benv) ta-alloca)
                  (let ((res (generate-node-ir body-node builder module benv
                                               di-builder di-scope location-map)))
                    (llvm-build-store builder res ep-a)))))))

(defmethod generate-node-ir ((node semantic-coop-op) builder module var-env di-builder di-scope location-map)
  "Cooperative-matrix op: fill / load / store / prefetch / map / map2."
  (flet ((gen (n) (generate-node-ir n builder module var-env di-builder di-scope location-map)))
    (let ((kind (semantic-coop-op-kind node))
          (rows (semantic-coop-op-rows node))
          (cols (semantic-coop-op-cols node))
          (use  (semantic-coop-op-use node))
          (layout (semantic-coop-op-layout node))
          (i64 (llvm-int64-type))
          ;; Endeavour 155: the matrix's REAL component type.  See header.
          (elem-llvm (%coop-op-elem-llvm node)))
      (flet ((origin (dim-node dim)
               (llvm-build-mul builder
                               (llvm-build-sext builder (gen dim-node) i64 "coop_tid")
                               (llvm-const-int i64 dim nil) "coop_orig")))
        (ecase kind
          (:fill
           (values (%coop-fill builder module (gen (semantic-coop-op-value-node node))
                               elem-llvm rows cols use)
                   nil))
          (:load
           ;; 156 Step 2: the tensor and the ORIGINS go to the load, not a pointer with the
           ;; coordinates already folded in.  A 2D block load needs the real surface (its
           ;; MemoryWidth/Pitch are bytes with a 64-byte minimum) and selects the tile by
           ;; Coordinate, so folding the origin into a pointer destroys what it needs.
           (values (%coop-load builder module (gen (semantic-coop-op-tensor-node node))
                               (origin (semantic-coop-op-ty node) rows)
                               (origin (semantic-coop-op-tx node) cols)
                               elem-llvm rows cols use layout)
                   nil))
          (:store
           (let* ((mat (gen (semantic-coop-op-value-node node)))
                  (tv  (gen (semantic-coop-op-tensor-node node)))
                  (orow (origin (semantic-coop-op-ty node) rows))
                  (ocol (origin (semantic-coop-op-tx node) cols)))
             (%coop-store builder module tv mat orow ocol elem-llvm rows cols use layout)
             (values nil nil)))
          (:prefetch
           (let* ((tv   (gen (semantic-coop-op-tensor-node node)))
                  (orow (origin (semantic-coop-op-ty node) rows))
                  (ocol (origin (semantic-coop-op-tx node) cols)))
             (multiple-value-bind (ptr stride)
                 (%coop-tensor-ptr+stride builder tv orow ocol layout elem-llvm)
               (%block-prefetch builder module ptr stride rows cols (%elem-llvm-bytes elem-llvm))
               (values nil nil))))
          (:map
           (%coop-map-ir node builder module var-env di-builder di-scope location-map rows cols use))
          (:map2
           (%coop-map2-ir node builder module var-env di-builder di-scope location-map rows cols use)))))))

;;;; ============================================================================================
;;;; Folded in from overlays/crisp-compiler-overlay.lisp on 2026-08-26.
;;;; These were appended to the overlay in this order and are kept in it, because
;;;; later definitions here reference earlier ones.
;;;; ============================================================================================
;;;; ============================================================================
;;;; Endeavour 155 Phase B — the element type reaches CODEGEN, not just the analyzer.
;;;;
;;;; THE DEFECT.  Phase 1 threaded the element type through the ANALYZER, so a semantic coop-op
;;;; node carries `(coop-matrix half 8 8 0)`.  Codegen then ignored it and passed a literal F32:
;;;;
;;;;     (:fill (values (%coop-fill builder module (gen ...) f32 rows cols use) nil))
;;;;     (:load          (%coop-load builder module ptr stride f32 rows cols use layout))
;;;;
;;;; so the emitted module was INTERNALLY INCONSISTENT — and silently so, because opaque pointers
;;;; mean LLVM never objects:
;;;;
;;;;     %"a-tile$f0" = alloca target("spirv.CooperativeMatrixKHR", half,  3, 8, 8, 0)
;;;;     %27 = call   target("spirv.CooperativeMatrixKHR", float, 3, 8, 8, 0) @__spirv_CompositeConstruct_0_8_8(float 0.0)
;;;;     store        target("spirv.CooperativeMatrixKHR", float, 3, 8, 8, 0) %27, ptr %"a-tile$f0"
;;;;
;;;; An f32 cooperative matrix stored into an f16 slot and read back as f16 — a REINTERPRET, not a
;;;; conversion.  That is why the disassembly showed both widths for every operand and ZERO
;;;; FConvert ops, and why the fp16 matmul measured 0.27 TFLOPS against oneMKL's 110.
;;;;
;;;; Note which parts were already right, because it explains why the bug was so quiet: the ALLOCA
;;;; came from the fragment's semantic type (half, correct), and __spirv_CooperativeMatrixMulAddKHR
;;;; derives its signature from LLVMTypeOf of the actual values (half, correct — Phase 1's %coop-mma
;;;; fix).  Only the producers disagreed, so every individual piece looked defensible in isolation.
;;;;
;;;; The mangled names gave it away: `__spirv_CompositeConstruct_0_8_8` and
;;;; `__spirv_CooperativeMatrixLoadKHR_0_8_8_as1` encode use/rows/cols and NO element type, so one
;;;; name necessarily served every element type — the signature could not be anything but wrong for
;;;; all but one of them.  %coop-call interns by name, so the FIRST declaration wins and the rest
;;;; silently alias it.  The mangling is left alone here (changing it is a wider change than the
;;;; failing rungs justify); what changes is that the type passed is now the matrix's own.
;;;;
;;;; THE MAP PATH IS REFUSED, NOT FIXED.  :map / :map2 extract scalar elements through f32 allocas
;;;; (cm_elem, cm_prm, cm_adj).  Making those width-correct is a real change to a path that no
;;;; failing rung exercises and that autodiff depends on, and this endeavour has already been
;;;; lengthened twice by fixing things it could not test.  A compile-time refusal that names the
;;;; limitation is the honest option — and it cannot regress anything today, since every kernel in
;;;; the tree that uses map is float.
;;;; ============================================================================

;; [superseded defun %coop-node-elem removed in consolidation -- a later copy in this file is the live one]
(defun %llvm-float-width (ty)
  "Bit width of an LLVM floating-point type, or NIL if TY is not one of the four Crisp knows.
   HALF and BFLOAT16 are both 16 bits and are DIFFERENT types — same width, not interchangeable."
  (cond ((cffi:pointer-eq ty (llvm-half-type))   16)
        ((cffi:pointer-eq ty (llvm-bfloat-type)) 16)
        ((cffi:pointer-eq ty (llvm-float-type))  32)
        ((cffi:pointer-eq ty (llvm-double-type)) 64)
        (t nil)))

;;;; ------------------------------------------------------------------------------------------
;;;; Endeavour 155 — a PREFETCH node has no matrix, so it fell back to f32.
;;;;
;;;; %coop-node-elem answered the question "what is this coop-op's element type?" by reading the
;;;; node's own `(coop-matrix ELEM rows cols use)` type, falling back to the VALUE node for a
;;;; :store (whose own type is 'void).  A :prefetch node has NEITHER -- it names a tensor and a
;;;; region, and produces no matrix at all -- so it fell through to FLOAT.
;;;;
;;;; The consequence was visible in the emitted IR of the benchmark kernel even after the address
;;;; and prefetch-size fixes landed:
;;;;
;;;;     8 call void @__spirv_Subgroup2DBlockPrefetchINTEL(i32 4, i32 16, i32 16 ...
;;;;    20 getelementptr float, ptr addrspace(1) %coop_base     <- 8 correct C stores + 12 prefetches
;;;;    18 getelementptr half,  ptr addrspace(1) %coop_base
;;;;
;;;; i.e. the A/B LOADS were correct while every PREFETCH of the same tensors still described them
;;;; as f32 -- twice as wide as the data, running off the end of the allocation.
;;;;
;;;; The fix is to ask the TENSOR when there is no matrix to ask.  That is the same source
;;;; %coop-elem-of uses on the analysis side; doing it here keeps codegen from needing a separate
;;;; notion of what a prefetch is prefetching.
;;;; ------------------------------------------------------------------------------------------
(defun %coop-node-elem (node)
  "The CRISP element type of the cooperative matrix a coop-op node operates on.

   Sources, in order:
     1. the node's own `(coop-matrix ELEM rows cols use)` type   — :fill / :load
     2. its VALUE node's type                                    — :store, whose own type is 'void
     3. its TENSOR node's element type                           — :prefetch, which has no matrix
   Anything unrecognised yields FLOAT, the pre-155 behaviour."
  (flet ((coop-elem (ty)
           (and (consp ty)
                (symbolp (first ty))
                (string= (symbol-name (first ty)) "COOP-MATRIX")
                (>= (length ty) 2)
                (second ty)))
         (tensor-elem (ty)
           ;; A tensor/matrix type spec carries its element type second: (tensor ELEM N ...).
           (and (consp ty)
                (symbolp (first ty))
                (member (symbol-name (first ty)) '("TENSOR" "MATRIX") :test #'string=)
                (>= (length ty) 2)
                (symbolp (second ty))
                (second ty))))
    (or (coop-elem (semantic-coop-op-type node))
        (let ((vn (semantic-coop-op-value-node node)))
          (and vn (coop-elem (semantic-node-type vn))))
        (let ((tn (semantic-coop-op-tensor-node node)))
          (and tn (tensor-elem (%ts-canonicalize-tensor-type (semantic-node-type tn)))))
        (let ((tn (semantic-coop-op-tensor-node node)))
          (and tn (tensor-elem (semantic-node-type tn))))
        'float)))

;; tests/run-specs.lisp
(defun %spv-int-widths (txt)
  "Alist of (type-id-string . width) for every OpTypeInt in TXT.
   Endeavour 155: needed because a bf16 cooperative matrix's component type is an INTEGER."
  (cl:let ((out cl:nil))
    (cl:dolist (toks (%spv-lines txt) (cl:nreverse out))
      (cl:when (cl:and (cl:string= (cl:second toks) "TypeInt")
                       (cl:>= (cl:length toks) 4))
        (cl:let ((w (cl:ignore-errors (cl:parse-integer (cl:fourth toks)))))
          (cl:when w (cl:push (cl:cons (cl:third toks) w) out)))))))

;; tests/run-specs.lisp  (REPLACES %spv-coop-matrices -- 155 bf16)
(defun %spv-coop-matrices (txt)
  "List of (RESULT-ID COMPONENT-WIDTH USE KIND) for every TypeCooperativeMatrixKHR in TXT.

   KIND is :FLOAT or :INT — Endeavour 155, because Intel encodes a bf16 matrix as 16-bit INTEGER
   components with the bfloat-ness carried by the MulAdd operands mask, so width alone no longer
   identifies the element type.  Either field may be NIL when the operand is not a scalar type or
   not a resolvable constant; callers must treat NIL as 'unknown', never as 'fine'."
  (cl:let ((floats (%spv-float-widths txt))
           (ints   (%spv-int-widths txt))
           (consts (%spv-int-constants txt))
           (out cl:nil))
    (cl:dolist (toks (%spv-lines txt) (cl:nreverse out))
      (cl:when (cl:and (cl:string= (cl:second toks) "TypeCooperativeMatrixKHR")
                       (cl:>= (cl:length toks) 8))
        (cl:let* ((comp (cl:fourth toks))
                  (fw (cl:cdr (cl:assoc comp floats :test #'cl:string=)))
                  (iw (cl:cdr (cl:assoc comp ints   :test #'cl:string=))))
          (cl:push (cl:list (cl:third toks)
                            (cl:or fw iw)
                            (cl:cdr (cl:assoc (cl:eighth toks) consts :test #'cl:string=))
                            (cl:cond (fw :float) (iw :int) (cl:t cl:nil)))
                   out))))))

;; tests/run-specs.lisp  (REPLACES %validate-coop-operand-elem -- 155 bf16)
(defun %validate-coop-operand-elem (spv-path want-width label &key require-ext int-components)
  "Assert that EVERY A/B cooperative matrix in SPV-PATH has component width WANT-WIDTH — and, when
   INT-COMPONENTS, that they are INTEGER components rather than float ones — and that every
   Accumulator is 32-bit float.  LABEL names the element type for the failure text; REQUIRE-EXT,
   when given, must appear in the module.

   Endeavour 155: the INT-COMPONENTS distinction is the difference between fp16 and bf16 on Intel.
   Both are 16 bits wide; only the KIND separates them, so checking width alone would let a bf16
   kernel silently emit fp16 matrices and still pass.

   DEGRADES TO PASS when llvm-spirv is unavailable (a CUDA-only box has no bundled bin/), matching
   %spv-contains-opcode-p: returns NIL only when the module WAS disassembled and the property is
   definitively absent."
  (cl:let* ((tool (resolve-tool-executable "llvm-spirv"))
            (txt-path (cl:format cl:nil "~a.155txt" (uiop:native-namestring spv-path)))
            (want-kind (cl:if int-components :int :float)))
    (cl:multiple-value-bind (o e code)
        (uiop:run-program (cl:list (uiop:native-namestring tool) "--to-text"
                                   (uiop:native-namestring spv-path) "-o" txt-path)
                          :output :string :error-output :string :ignore-error-status cl:t)
      (cl:declare (cl:ignore o e))
      (cl:if (cl:or (cl:not (cl:zerop code)) (cl:not (probe-file txt-path)))
          (cl:progn
            (cl:format cl:*error-output*
                       "  (~a: llvm-spirv unavailable or failed — SKIPPING, not failing)~%" label)
            cl:t)
          (cl:let ((txt (uiop:read-file-string txt-path)))
            (cl:ignore-errors (cl:delete-file txt-path))
            (cl:let* ((mats (%spv-coop-matrices txt))
                      (ops  (cl:remove-if-not (cl:lambda (m) (cl:member (cl:third m) (cl:list 0 1))) mats))
                      (accs (cl:remove-if-not (cl:lambda (m) (cl:eql (cl:third m) 2)) mats))
                      (bad-ops (cl:remove-if (cl:lambda (m)
                                               (cl:and (cl:eql (cl:second m) want-width)
                                                       (cl:eq (cl:fourth m) want-kind)))
                                             ops))
                      (bad-acc (cl:remove-if (cl:lambda (m)
                                               (cl:and (cl:eql (cl:second m) 32)
                                                       (cl:eq (cl:fourth m) :float)))
                                             accs)))
              (cl:cond
                ((cl:null mats)
                 (cl:format cl:*error-output*
                            "FAIL: no cooperative matrix in the module at all — the MMA did not lower.~%")
                 cl:nil)
                ((cl:null ops)
                 (cl:format cl:*error-output*
                            "FAIL: no A/B-use cooperative matrix — operands did not reach the MMA.~%")
                 cl:nil)
                (bad-ops
                 (cl:format cl:*error-output*
                            "FAIL: ~d of ~d A/B cooperative matrices are not ~a (~d-bit ~a).~%Offenders (result-id, component-width, kind, use):~%"
                            (cl:length bad-ops) (cl:length ops) label want-width
                            (cl:string-downcase (cl:symbol-name want-kind)))
                 (cl:dolist (m bad-ops)
                   (cl:format cl:*error-output* "    id ~a  component=~a-bit ~a  use=~a~%"
                              (cl:first m) (cl:or (cl:second m) "?")
                              (cl:or (cl:fourth m) "?") (%spv-use-name (cl:third m))))
                 cl:nil)
                (bad-acc
                 (cl:format cl:*error-output*
                            "FAIL: ~d accumulator matrix/matrices are not fp32.  A ~a MMA~%accumulates in fp32; an all-~a module is as wrong as an all-f32 one.~%"
                            (cl:length bad-acc) label label)
                 cl:nil)
                ((cl:null accs)
                 (cl:format cl:*error-output*
                            "FAIL: no Accumulator cooperative matrix — nothing is accumulating in fp32.~%")
                 cl:nil)
                ((cl:and require-ext (cl:not (cl:search require-ext txt)))
                 (cl:format cl:*error-output*
                            "FAIL: module uses ~a but does not declare ~a — llvm-spirv would refuse it.~%"
                            label require-ext)
                 cl:nil)
                (cl:t cl:t))))))))

;;;; ============================================================================
;;;; Endeavour 155 — bf16 ON INTEL, THE WAY INTEL ACTUALLY ENCODES IT.
;;;;
;;;; Crisp emitted bf16 as a genuine bfloat cooperative-matrix component type and requested
;;;; SPV_KHR_bfloat16.  The BMG driver's SPIR-V reader does not implement that extension: it
;;;; reports `unknown extension 'SPV_KHR_bfloat16'` and then dies.  The obvious readings were
;;;; "wait for a driver" or "switch to SPV_INTEL_subgroup_matrix_multiply_accumulate".  BOTH ARE
;;;; WRONG, and compiling Intel's own bf16 joint_matrix kernel and disassembling it shows why.
;;;;
;;;; WHAT INTEL EMITS.  Same extension Crisp uses, same opcode Crisp uses:
;;;;
;;;;    bf16:   TypeInt 25 16 0                      <- a 16-bit INTEGER, not a float type
;;;;            TypeCooperativeMatrixKHR 27 25 ...   <- A and B use the INTEGER component
;;;;            CooperativeMatrixMulAddKHR 22 35 30 34 23 64
;;;;                                                      ^^ operands mask 0x40
;;;;            extensions: SPV_KHR_cooperative_matrix ONLY
;;;;
;;;;    half:   TypeFloat 25 16                      <- a real f16 float type
;;;;            CooperativeMatrixMulAddKHR ... 0     <- mask 0
;;;;
;;;; So bf16 is carried as raw 16-bit integers and its bfloat-ness is signalled by ONE BIT on the
;;;; MulAdd: 0x40, MatrixAAndBBFloat16ComponentsINTEL.  No bfloat type exists in the module, so no
;;;; SPV_KHR_bfloat16 is needed — and SPV_INTEL_bfloat16_conversion is not needed either (it
;;;; provides SCALAR f32<->bf16 conversion ops, which an MMA does not use; Intel's own kernel does
;;;; not declare it).
;;;;
;;;; This also explains why fp16 started working the moment the element type reached codegen:
;;;; Crisp's fp16 encoding was ALREADY byte-for-byte what Intel emits — real f16 components,
;;;; mask 0.  Only bf16 differed, and it differed by choosing the newer, more principled encoding
;;;; that this driver does not yet read.
;;;;
;;;; PORTABILITY, STATED.  0x40 is an INTEL-vendored value in the KHR operands enum, and the
;;;; module declares no INTEL extension for it — that is what Intel's own output does and it works
;;;; here.  Whether another KHR cooperative-matrix implementation accepts it is unknown, so this
;;;; is applied on the SPIR-V backend only, which is the Intel path.  A different vendor reaching
;;;; the SPV backend would want this behind a hardware-profile key.
;;;; ============================================================================
(defun %coop-op-elem-llvm (node)
  "The LLVM type for a coop-op node's component type (see %coop-node-elem).

   Endeavour 155: BFLOAT16 lowers to a 16-BIT INTEGER, not to LLVM `bfloat`.  That is how Intel
   encodes a bf16 cooperative matrix (see header) — the type carries no float-ness and the MulAdd
   operands mask supplies it.  i16 is also the correct width for the tile ADDRESS arithmetic, so
   one answer serves both uses.

   Endeavour 204: CHAR / UCHAR are i8 and INT / UINT are i32; the sign is the operands mask's job."
  (let* ((e (%coop-node-elem node))
         (prim (%elem-prim-name e)))
    (cond ((member prim '("CHAR" "UCHAR") :test #'equal) (llvm-int8-type))
          ((member prim '("INT" "UINT") :test #'equal)   (llvm-int32-type))
          ((string= (symbol-name e) "HALF")     (llvm-half-type))
          ((string= (symbol-name e) "BFLOAT16") (crisp.llvm-bindings::llvm-int16-type))
          ((string= (symbol-name e) "DOUBLE")   (llvm-double-type))
          (t                                    (llvm-float-type)))))

(defun %coop-coerce-scalar (builder val want-ty name)
  "Coerce scalar VAL to WANT-TY, if it is not already that type.

   Float-to-float goes by fptrunc / fpext (Endeavour 155, fp16).

   FLOAT TO i16 IS THE bf16 FILL.  A bf16 cooperative matrix has INTEGER components, so filling
   one with a literal `0.0` means storing that float's BF16 BIT PATTERN as an i16.  bfloat16 is
   the top half of an IEEE f32, so the encoding is a bitcast to i32, a 16-bit logical shift right,
   and a truncate — no bfloat type is introduced anywhere, which is the entire point (see the bf16
   header).  This truncates rather than round-to-nearest; for the 0.0 that fills every accumulator
   and operand tile it is exact, and a rounding form would need a bfloat type or a carry chain to
   express.

   INTEGER TO INTEGER IS THE int8 FILL (Endeavour 207).  A `char` operand tile filled with the
   literal `0` arrives as an i32 and must become an i8, or the CompositeConstruct call disagrees
   with its own declaration and llvm-spirv refuses the module ('Can't translate function
   pointer').  Narrowing truncates and widening sign-extends; the sign of a cooperative-matrix
   element is the MulAdd operands mask's job, so sign-extension is only ever applied to a literal.

   LLVM has no direct cast between two DIFFERENT 16-bit float types, so half<->bfloat16 would route
   through f32; that path cannot arise from a literal today."
  (let* ((have (llvm-type-of val))
         (i16  (crisp.llvm-bindings::llvm-int16-type))
         (i32  (crisp.llvm-bindings::llvm-int32-type))
         (int-kind 8)                                   ; LLVMIntegerTypeKind
         (have-int (= (llvm-get-type-kind have) int-kind))
         (want-int (= (llvm-get-type-kind want-ty) int-kind)))
    (cond
      ((cffi:pointer-eq have want-ty) val)
      ;; f32 -> bf16 bits, carried as i16
      ((and (cffi:pointer-eq want-ty i16) (%llvm-float-width have))
       (let* ((as-f32 (if (cffi:pointer-eq have (llvm-float-type))
                          val
                          (llvm-build-fp-ext builder val (llvm-float-type) "bf_f32")))
              (bits (crisp.llvm-bindings::llvm-build-bit-cast builder as-f32 i32 "bf_bits"))
              (hi   (crisp.llvm-bindings::llvm-build-l-shr
                     builder bits (crisp.llvm-bindings::llvm-const-int i32 16 nil) "bf_hi")))
         (crisp.llvm-bindings::llvm-build-trunc builder hi i16 name)))
      ;; integer -> integer of another width (207: the int8 operand fill)
      ((and have-int want-int)
       (let ((hw (crisp.llvm-bindings::llvm-get-int-type-width have))
             (ww (crisp.llvm-bindings::llvm-get-int-type-width want-ty)))
         (log:debug "207 %coop-coerce-scalar: i~d -> i~d (~a)" hw ww name)
         (if (> hw ww)
             (crisp.llvm-bindings::llvm-build-trunc builder val want-ty name)
             (crisp.llvm-bindings::llvm-build-sext builder val want-ty name))))
      (t
       (let ((hw (%llvm-float-width have))
             (ww (%llvm-float-width want-ty)))
         (cond
           ((not (and hw ww)) val)
           ((> hw ww) (llvm-build-fp-trunc builder val want-ty name))
           ((< hw ww) (llvm-build-fp-ext   builder val want-ty name))
           (t (llvm-build-fp-trunc builder
                                   (llvm-build-fp-ext builder val (llvm-float-type)
                                                      (format nil "~a_via_f32" name))
                                   want-ty name))))))))

(defun %elem-llvm-bytes (elem-llvm)
  "Bytes per element for an LLVM scalar type, defaulting to 4 — which is what every hardcoded
   constant this replaces assumed.

   Endeavour 155 (bf16): must handle INTEGER types, not just floats.  Once bf16 lowered to i16,
   the float-only lookup returned NIL and fell back to 4, so %block-prefetch again described a
   2-byte surface as 4-byte — twice as wide as the data, off the end of the allocation.  The
   symptom was the one already seen for fp16: a constant ~500 ms at every problem size with wrong
   results, i.e. a GPU fault and reset, in the kernel that prefetches and not in the one that
   does not."
  (let ((bits (and elem-llvm
                   (or (%llvm-float-width elem-llvm)
                       (cond ((cffi:pointer-eq elem-llvm (crisp.llvm-bindings::llvm-int8-type))   8)
                             ((cffi:pointer-eq elem-llvm (crisp.llvm-bindings::llvm-int16-type)) 16)
                             ((cffi:pointer-eq elem-llvm (crisp.llvm-bindings::llvm-int32-type)) 32)
                             ((cffi:pointer-eq elem-llvm (crisp.llvm-bindings::llvm-int64-type)) 64)
                             (t nil))))))
    (if bits (max 1 (floor bits 8)) 4)))

(defun %llvm-const-int-value (val)
  "If VAL is an LLVM ConstantInt, its signed value; otherwise NIL."
  (when (and val (not (cffi:null-pointer-p val)))
    (let ((ci (crisp.llvm-bindings::llvm-is-a-constant-int val)))
      (unless (cffi:null-pointer-p ci)
        (crisp.llvm-bindings::llvm-const-int-get-sext-value ci)))))

(defun %llvm-instr-opcode (val)
  "If VAL is an LLVM Instruction, its opcode as an LLVMOpcode integer; otherwise NIL.

   Guarded by LLVMIsAInstruction because LLVMGetInstructionOpcode is an unchecked
   unwrap<Instruction> -- handing it a constant or a function argument crashes the process.  That
   exact trap is what BUG 033 turned out to be, in LLVMInstructionSetDebugLoc."
  (when (and val (not (cffi:null-pointer-p val)))
    (let ((i (crisp.llvm-bindings::llvm-is-a-instruction val)))
      (unless (cffi:null-pointer-p i)
        (crisp.llvm-bindings::llvm-get-instruction-opcode i)))))


;;
;; The first cut wrote an !spirv.ExecutionMode entry, exactly as endeavour 126 does for the denorm
;; modes, and the log confirmed it ran -- but the mode never reached the SPIR-V.  The translator
;; drops it: ExecutionMode SubgroupSize (35) requires the SubgroupDispatch capability, which Crisp
;; does not declare, and the translator will not invent a capability to satisfy a raw execution-mode
;; request.  Its supported route from LLVM is the FUNCTION-LEVEL metadata that OpenCL C's
;; __attribute__((intel_reqd_sub_group_size(N))) lowers to; the translator recognises that, emits
;; the execution mode AND declares the capability that makes it legal.
;;
;; Two further traps, both of which produced a stale .spt rather than a loud failure:
;;   - FUNC was passed to llvm-get-module-context, which takes a MODULE.  Unchecked unwrap,
;;     same family as BUG 033.
;;   - llvm-global-set-metadata / llvm-get-md-kind-id-in-context are NOT exported from
;;     crisp.llvm-bindings, so unqualified references are undefined in crisp.compiler.  That
;;     aborted the compile, left the previous .spv in place, and every check read the old file.
;;
;; So this is not "a different way to write the same thing" -- it is the difference between asking
;; for a mode and asking for the FEATURE, and only the latter brings its capability with it.
(defvar *173-subgroup-pinned* nil
  "T when the kernel currently being generated had its SPIR-V subgroup size pinned by 156.
   Set by %emit-spirv-subgroup-size-execution-mode at function setup, read by
   %shuffle-check-pinned (endeavour 173, D7).")

(defun %173-ensure-grad-dispatch-decls (semantic-function)
  "BUG 066: a _GRAD kernel has no entry in *kernel-dispatch-declarations* under its OWN name, so
   %emit-spirv-subgroup-size-execution-mode read a NIL local-size for it and declined to pin --
   leaving every differentiated kernel on Intel running at a driver-chosen subgroup size while
   its forward twin was pinned.

   The gradient kernel is launched with the same GEOMETRY as its forward kernel, so it inherits
   those keys and only those; see *GRAD-INHERITABLE-DISPATCH-KEYS* for why the rest stay behind.

   If another generated-kernel suffix ever joins _GRAD, this needs widening."
  (let* ((kname (semantic-function-name semantic-function))
         (name (and kname (symbol-name kname))))
    (when (and name
               (not (gethash kname *kernel-dispatch-declarations*))
               (> (length name) 5)
               (string= "_GRAD" (subseq name (- (length name) 5))))
      (let* ((base (subseq name 0 (- (length name) 5)))
             (base-sym (find-symbol base (symbol-package kname)))
             (decls (and base-sym (gethash base-sym *kernel-dispatch-declarations*))))
        (when decls
          (let ((geom nil))
            (dolist (k *grad-inheritable-dispatch-keys*)
              (let ((v (getf decls k :%absent)))
                (unless (eq v :%absent)
                  (setf geom (append geom (list k v))))))
            (when geom
              (setf (gethash kname *kernel-dispatch-declarations*) geom)
              (log:info "175: ~a inherits launch geometry ~s from ~a (scheduling keys withheld)"
                        kname (loop for (k nil) on geom by #'cddr collect k) base-sym))))))))

(defun %emit-spirv-subgroup-size-execution-mode (func module semantic-function)
  "Endeavour 156 Phase 0: pin kernel FUNC's subgroup size to the active hardware profile's
   :simd-width, so the width Crisp ASSUMES when computing warp counts and the width IGC COMPILES
   are the same value by contract rather than by coincidence.

   Attaches !intel_reqd_sub_group_size to the kernel.  The LLVM->SPIR-V translator turns that into
   OpExecutionMode SubgroupSize together with the SubgroupDispatch capability it requires; writing
   the execution mode directly does NOT work, because the capability would be missing and the
   translator silently drops the mode (observed 2026-08-24).

   Emits nothing -- preserving pre-156 behaviour exactly -- unless a profile names a :simd-width and
   the kernel's compile-time local-size is a whole multiple of it that is at least as large.  See
   the Phase 0 header for why that guard is deliberately narrow.

   Endeavour 173 adds two things.  (a) A _GRAD kernel first inherits its forward kernel's dispatch
   declarations, without which it could never be pinned at all -- see %173-ensure-grad-dispatch-decls
   and BUG 066.  (b) Each branch records whether the size was pinned in *173-SUBGROUP-PINNED*, so a
   shuffle generated later in this kernel can refuse a warp width nobody guaranteed (D7).  The flag
   is set HERE, inside the decision, rather than re-derived by a second copy of these conditions."
  (%173-ensure-grad-dispatch-decls semantic-function)
  (setf *173-subgroup-pinned* nil)
  (let* ((profile (active-hardware-profile))
         (simd    (and profile (getf profile :simd-width)))
         (kname   (semantic-function-name semantic-function))
         (disp    (and kname (gethash kname *kernel-dispatch-declarations*)))
         (dims    (and disp (%hp-local-size-dims (getf disp :local-size))))
         (total   (and dims (reduce #'* dims))))
    (cond
      ((not (integerp simd))
       (log:debug "subgroup-size: no :simd-width in the active profile for ~a; not pinning." kname))
      ((not total)
       (log:debug "subgroup-size: local-size for ~a is not compile-time known; not pinning." kname))
      ((or (< total simd) (not (zerop (mod total simd))))
       (log:info "subgroup-size: local-size ~a for ~a is not a whole multiple of simd-width ~a; not pinning."
                 total kname simd))
      (t
       (setf *173-subgroup-pinned* t)
       (let* ((ctx  (llvm-get-module-context module))
              (i32  (llvm-int32-type))
              (name "intel_reqd_sub_group_size")
              (kind (crisp.llvm-bindings::llvm-get-md-kind-id-in-context ctx name (length name)))
              (size-md (llvm-value-as-metadata (llvm-const-int i32 simd 0))))
         (cffi:with-foreign-object (arr :pointer 1)
           (setf (cffi:mem-aref arr :pointer 0) size-md)
           (let ((node (llvm-md-node-in-context2 ctx arr 1)))
             (crisp.llvm-bindings::llvm-global-set-metadata func kind node)))
         (log:info "subgroup-size: pinned ~a to SubgroupSize ~a (local-size ~a = ~a subgroup~:p)."
                   kname simd total (floor total simd)))))
    ;; 173: the per-kernel verdict on one line.  This is the log that exposed BUG 066 -- a
    ;; forward kernel reading T beside its _GRAD twin reading NIL.
    (log:debug "173: subgroup pinned for ~a = ~a" kname *173-subgroup-pinned*))
  ;; Endeavour 175 (BUG 076): the kernel-scope D7 check, which needs the pinning verdict this
  ;; function has just computed.  Appended here rather than called from the caller because
  ;; *173-SUBGROUP-PINNED* is only meaningful at this point.
  (%175-check-kernel-warp-collective-pinning semantic-function *173-subgroup-pinned*))

;;; ---------------------------------------------------------------------------
;;; Endeavour 173 — shuffle codegen (PTX + SPIR-V).
;;; ---------------------------------------------------------------------------
;;; THE ONE REAL SEMANTIC DIFFERENCE BETWEEN THE BACKENDS, and it decides this whole design:
;;; when a shift runs off the end, PTX's shfl.sync.up/down return the caller's OWN value (the
;;; instruction has a predicate for exactly that), but SPIR-V says an out-of-range
;;; OpGroupNonUniformShuffleUp/Down is UNDEFINED.  Crisp promises the CUDA rule, so SPIR-V
;;; cannot simply use the matching opcode.
;;;
;;; Rather than shuffle-then-select, the target lane itself is CLAMPED TO THE CALLER when the
;;; source would be out of range, and a plain OpGroupNonUniformShuffle reads it.  Reading your
;;; own lane returns your own value -- which IS the rule -- so one shuffle does the job with no
;;; select, and (usefully) no select binding, which llvm-bindings does not have.
;;;
;;; The validity flag is folded in arithmetically: target = lane -/+ delta*zext(valid).  When
;;; invalid that term is zero and the target is the caller's own lane.
;;;
;;; SEGMENTATION falls out of the same formula.  With k = lane & (width-1):
;;;     idx   target = (lane & ~(width-1)) | (idx & (width-1))
;;; which at width = warp reduces to idx & (warp-1) -- i.e. CUDA's "srcLane modulo width" --
;;; because lane < warp makes the first term zero.  So there is ONE formula, not two.
;;;
;;; xor keeps the native opcode on both backends (bfly / OpGroupNonUniformShuffleXor): D5
;;; guarantees mask < width, so an xor can never leave its segment and needs no arithmetic.
;;; That matters -- xor is the hot path for reductions and stays a single instruction.

(defun %shuffle-index-i32 (builder idx-val idx-type)
  "Narrows a shuffle index/delta/mask to the i32 the hardware ops take."
  (let ((i32 (crisp.llvm-bindings::llvm-int32-type)))
    (case idx-type
      ((long ulong) (crisp.llvm-bindings::llvm-build-trunc builder idx-val i32 "shfl_idx"))
      ((int uint) idx-val)
      (t (error 'crisp-compiler-error
                :message (format nil "a shuffle index must be an integer, got ~a" idx-type))))))

(defun %shuffle-ptx (builder module op val idx width)
  "One 32-bit shuffle via the NVVM intrinsics, which map 1:1 to shfl.sync.{idx,up,down,bfly}.

   The `c` operand packs the segment mask with the clamp value exactly as CUDA does:
   c = ((warpSize - width) << 8) | clamp, where clamp is 0 for .up and 0x1f otherwise.
   Membermask is the full warp, which is legitimate because D6 rejects a shuffle reached
   from divergent control flow -- every lane is here."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (warp (%173-warp-size))
         (clamp (if (eq op :up) 0 #x1f))
         (c (logior (ash (- warp width) 8) clamp))
         (name (ecase op
                 (:idx  "llvm.nvvm.shfl.sync.idx.i32")
                 (:up   "llvm.nvvm.shfl.sync.up.i32")
                 (:down "llvm.nvvm.shfl.sync.down.i32")
                 (:xor  "llvm.nvvm.shfl.sync.bfly.i32"))))
    (log:debug "173 ptx shuffle: ~a width=~a c=#x~x" name width c)
    (%coop-call builder module name i32
                (list i32 i32 i32 i32)
                (list (crisp.llvm-bindings::llvm-const-int i32 #xFFFFFFFF nil)
                      val idx
                      (crisp.llvm-bindings::llvm-const-int i32 c nil)))))

(defun %shuffle-spv-target (builder lane op idx width)
  "The absolute target lane for a SPIR-V shuffle -- see the section header.  Clamps to LANE
   itself when the source would leave the segment, which reproduces the CUDA own-value rule."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (wmask (crisp.llvm-bindings::llvm-const-int i32 (1- width) nil))
         (k (crisp.llvm-bindings::llvm-build-and builder lane wmask "shfl_k")))
    (ecase op
      (:idx
       (let ((base (crisp.llvm-bindings::llvm-build-and
                    builder lane
                    (crisp.llvm-bindings::llvm-const-int
                     i32 (logand (lognot (1- width)) #xFFFFFFFF) nil)
                    "shfl_base"))
             (off (crisp.llvm-bindings::llvm-build-and builder idx wmask "shfl_off")))
         (crisp.llvm-bindings::llvm-build-or builder base off "shfl_tgt")))
      (:up
       ;; valid = k >= delta
       (let* ((p (crisp.llvm-bindings::llvm-build-icmp
                  builder crisp.llvm-bindings::+llvm-int-uge+ k idx "shfl_ok"))
              (vz (crisp.llvm-bindings::llvm-build-zext builder p i32 "shfl_okz"))
              (d (crisp.llvm-bindings::llvm-build-mul builder idx vz "shfl_d")))
         (crisp.llvm-bindings::llvm-build-sub builder lane d "shfl_tgt")))
      (:down
       ;; valid = k + delta < width
       (let* ((sum (crisp.llvm-bindings::llvm-build-add builder k idx "shfl_sum"))
              (p (crisp.llvm-bindings::llvm-build-icmp
                  builder crisp.llvm-bindings::+llvm-int-ult+ sum
                  (crisp.llvm-bindings::llvm-const-int i32 width nil) "shfl_ok"))
              (vz (crisp.llvm-bindings::llvm-build-zext builder p i32 "shfl_okz"))
              (d (crisp.llvm-bindings::llvm-build-mul builder idx vz "shfl_d")))
         (crisp.llvm-bindings::llvm-build-add builder lane d "shfl_tgt"))))))

(defun %shuffle-spv (builder module op val idx width)
  "One 32-bit shuffle via the SPIR-V group-non-uniform ops.  Scope operand 3 = Subgroup."
  (%shuffle-check-pinned nil)
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (scope (crisp.llvm-bindings::llvm-const-int i32 3 nil)))
    (if (eq op :xor)
        (%coop-call builder module "__spirv_GroupNonUniformShuffleXor" i32
                    (list i32 i32 i32) (list scope val idx))
        (let* ((lane (%call-spirv-uint-global-builtin builder module "SubgroupLocalInvocationId"))
               (target (%shuffle-spv-target builder lane op idx width)))
          (%coop-call builder module "__spirv_GroupNonUniformShuffle" i32
                      (list i32 i32 i32) (list scope val target))))))

(defun %shuffle-emit-i32 (builder module op val idx width)
  "One 32-bit shuffle on the active backend."
  (if (eq *target-backend* :ptx)
      (%shuffle-ptx builder module op val idx width)
      (%shuffle-spv builder module op val idx width)))

(defun %shuffle-emit-i64 (builder module op val64 idx width)
  "D9: the hardware moves 32 bits, so a 64-bit value is split into hi/lo halves, shuffled
   SEPARATELY, and recombined.  Both halves take the same op, index and width, so the two
   shuffles agree about which lane they are reading."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (i64 (crisp.llvm-bindings::llvm-int64-type))
         (lo (crisp.llvm-bindings::llvm-build-trunc builder val64 i32 "shfl_lo"))
         (hi64 (crisp.llvm-bindings::llvm-build-l-shr
                builder val64 (crisp.llvm-bindings::llvm-const-int i64 32 nil) "shfl_hi64"))
         (hi (crisp.llvm-bindings::llvm-build-trunc builder hi64 i32 "shfl_hi"))
         (slo (%shuffle-emit-i32 builder module op lo idx width))
         (shi (%shuffle-emit-i32 builder module op hi idx width))
         (zlo (crisp.llvm-bindings::llvm-build-zext builder slo i64 "shfl_zlo"))
         (zhi (crisp.llvm-bindings::llvm-build-zext builder shi i64 "shfl_zhi"))
         (hish (crisp.llvm-bindings::llvm-build-shl
                builder zhi (crisp.llvm-bindings::llvm-const-int i64 32 nil) "shfl_hish")))
    (crisp.llvm-bindings::llvm-build-or builder hish zlo "shfl_join")))

(defmethod generate-node-ir ((node semantic-shuffle) builder module var-env di-builder di-scope location-map)
  "A warp shuffle.  Floats ride through the integer path by bitcast -- the hardware moves
   bits, not numbers -- and 64-bit values are decomposed (D9)."
  (flet ((gen (n) (generate-node-ir n builder module var-env di-builder di-scope location-map)))
    (let* ((ty (semantic-shuffle-type node))
           (op (semantic-shuffle-op node))
           (width (semantic-shuffle-width node))
           (idx-node (semantic-shuffle-index node))
           (val (gen (semantic-shuffle-value node)))
           (idx (%shuffle-index-i32 builder (gen idx-node)
                                    (get-single-value-type idx-node)))
           (i32 (crisp.llvm-bindings::llvm-int32-type))
           (i64 (crisp.llvm-bindings::llvm-int64-type)))
      (log:debug "173 codegen shuffle: op=~a ty=~a width=~a backend=~a" op ty width *target-backend*)
      (values
       (ecase ty
         ((int uint)
          (%shuffle-emit-i32 builder module op val idx width))
         ((float)
          (let* ((bits (crisp.llvm-bindings::llvm-build-bit-cast builder val i32 "shfl_fbits"))
                 (res (%shuffle-emit-i32 builder module op bits idx width)))
            (crisp.llvm-bindings::llvm-build-bit-cast
             builder res (resolve-type-to-llvm 'float) "shfl_fval")))
         ((long ulong)
          (%shuffle-emit-i64 builder module op val idx width))
         ((double)
          (let* ((bits (crisp.llvm-bindings::llvm-build-bit-cast builder val i64 "shfl_dbits"))
                 (res (%shuffle-emit-i64 builder module op bits idx width)))
            (crisp.llvm-bindings::llvm-build-bit-cast
             builder res (resolve-type-to-llvm 'double) "shfl_dval"))))
       nil))))

(defun %shuffle-check-pinned (location)
  "NO LONGER CHECKS ANYTHING -- kept so the emit sites need no edit.  See
   %175-CHECK-KERNEL-WARP-COLLECTIVE-PINNING, which asks the same question once per KERNEL over
   the call graph instead of once per emitted shuffle inside whatever function happens to be
   under construction.  The per-shuffle form could not see past its own function and therefore
   refused every helper (BUG 076) while missing every kernel whose shuffle was in a helper.
   On fold-back, delete this and its call in %shuffle-spv."
  (declare (ignore location))
  nil)


(defun %kernel-mma-lowering (semantic-function)
  "The lowering SEMANTIC-FUNCTION declared, or :coop-matrix when it declared none.

   Reads the dispatch plist the analyzer populated, so the validation and the refusal have already
   happened by the time codegen asks."
  (let* ((name (and semantic-function (semantic-function-name semantic-function)))
         (plist (and name (gethash name *kernel-dispatch-declarations*))))
    (or (getf plist :mma-lowering) :coop-matrix)))

;;;; ------------------------------------------------------------------------------------------
;;;; Endeavour 155 — bf16 becomes i16 AT THE ONE PLACE COOP TYPES ARE BUILT.
;;;;
;;;; Changing %coop-op-elem-llvm covered the fill / load / store / address paths, but not the
;;;; FRAGMENT ALLOCA, which reaches LLVM by a different route: resolve-type-to-llvm sees the
;;;; semantic `(coop-matrix bfloat16 8 16 0)` and resolves the element through the type registry,
;;;; where bfloat16 maps to LLVM `bfloat`.  The result was a module that disagreed with itself —
;;;; i16 matrices from the fill, `bfloat` matrices in the MulAdd operands:
;;;;
;;;;     %27 = call target("spirv.CooperativeMatrixKHR", i16, 3, 8, 16, 0) @__spirv_CompositeConstruct_0_8_16(float 0.0)
;;;;     ... @__spirv_CooperativeMatrixMulAddKHR(target("spirv.CooperativeMatrixKHR", bfloat, 3, 8, 16, 0) ...
;;;;
;;;; %coop-type is the single choke point every cooperative-matrix LLVM type passes through — the
;;;; alloca path calls it via resolve-type-to-llvm, and codegen calls it directly.  Making the
;;;; substitution HERE means every route agrees by construction, rather than requiring each route
;;;; to remember.  That is the same lesson as the six element-type layers: put the decision where
;;;; the thing is CONSTRUCTED, not at each site that consumes it.
;;;;
;;;; Scoped to :spirv because it is an Intel encoding (see the bf16 header); on any other backend
;;;; a bfloat element passes through untouched.
;;;; ------------------------------------------------------------------------------------------
;;;; RELOCATED during the overlay consolidation: this narrative sat above the superseded
;;;; %coop-type, which is now a one-line dispatcher.  Its subject -- where the bf16->i16
;;;; substitution is made -- moved into %coop-type-impl below, so the explanation moved with it.

;; overlays/crisp-compiler-overlay.lisp  (156 Step 1: %coop-type becomes a lowering-dispatched protocol)
(defgeneric %coop-type-impl (lowering elem-llvm rows cols use)
  (:documentation "The LLVM type of one MMA fragment.  :coop-matrix yields an opaque
   CooperativeMatrixKHR type; a vector-based lowering yields a concrete vector type instead, which
   is the main reason this is a dispatch point at all.

   Dispatched on the active MMA lowering; see *mma-lowering*."))

(defmethod %coop-type-impl ((lowering (eql :coop-matrix)) elem-llvm rows cols use)
  (declare (ignorable lowering))
  "Build target(\"spirv.CooperativeMatrixKHR\", ELEM-LLVM, 3, ROWS, COLS, USE) in the
   global context (= the module's context, so the type matches).

   Endeavour 155: an LLVM `bfloat` element is rewritten to i16 on the SPIR-V backend, because that
   is how Intel encodes a bf16 cooperative matrix — raw 16-bit integers, with the bfloat-ness
   carried by the MulAdd operands mask (0x40).  Emitting a real bfloat type instead requires
   SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement."
  (let* ((bf (crisp.llvm-bindings::llvm-bfloat-type))
         (elem (if (and (eq *target-backend* :spirv)
                        elem-llvm
                        (cffi:pointer-eq elem-llvm bf))
                   (crisp.llvm-bindings::llvm-int16-type)
                   elem-llvm))
         (ctx (crisp.llvm-bindings::llvm-get-global-context)))
    (cffi:with-foreign-objects ((tps :pointer 1) (ips :unsigned-int 4))
      (setf (cffi:mem-aref tps :pointer 0) elem
            (cffi:mem-aref ips :unsigned-int 0) 3          ; Subgroup scope
            (cffi:mem-aref ips :unsigned-int 1) rows
            (cffi:mem-aref ips :unsigned-int 2) cols
            (cffi:mem-aref ips :unsigned-int 3) use)
      (crisp.llvm-bindings::llvm-target-ext-type-in-context
       ctx "spirv.CooperativeMatrixKHR" tps 1 ips 4))))

;; overlays/crisp-compiler-overlay.lisp  (156 Step 1: %coop-fill becomes a lowering-dispatched protocol)
(defgeneric %coop-fill-impl (lowering builder module init-val elem-llvm rows cols use)
  (:documentation "Materialise a fragment with a scalar initial value.

   Dispatched on the active MMA lowering; see *mma-lowering*."))

(defmethod %coop-fill-impl ((lowering (eql :coop-matrix)) builder module init-val elem-llvm rows cols use)
  (declare (ignorable lowering))
  "Construct a coop matrix filled with INIT-VAL (scalar) via __spirv_CompositeConstruct.

   Endeavour 155: INIT-VAL is coerced to ELEM-LLVM first.  Before the element type reached
   codegen this was vacuous — everything was f32, so the literal already matched.  Now that the
   matrix carries the tile's real element type, the literal has to follow it."
  (%coop-call builder module
              (format nil "__spirv_CompositeConstruct_~d_~d_~d" use rows cols)
              (%coop-type elem-llvm rows cols use)
              (list elem-llvm)
              (list (%coop-coerce-scalar builder init-val elem-llvm "coop_init"))))

;; overlays/crisp-compiler-overlay.lisp  (156 Step 1: %coop-tensor-ptr+stride becomes a lowering-dispatched protocol)
(defgeneric %coop-tensor-ptr+stride-impl (lowering builder tensor-val orow ocol layout &optional elem-llvm)
  (:documentation "Turn a tensor plus a tile origin into (values element-ptr stride) for one
   fragment access.  A payload-based lowering would not produce a pointer at all, which is why the
   dispatch is here rather than inside the load.

   Dispatched on the active MMA lowering; see *mma-lowering*."))

(defmethod %coop-tensor-ptr+stride-impl ((lowering (eql :coop-matrix)) builder tensor-val orow ocol layout &optional elem-llvm)
  (declare (ignorable lowering))
  "From a Crisp tensor STRUCT value, return (values element-ptr stride-i64) for the coop tile whose
   element origin is (OROW, OCOL) -- both i64 LLVM values.  Tensor layout: field0 = parent storage
   {ptr,i64}, field2 = strides [N x i64].  Leading dim = strides[0] (RowMajor) / strides[1]
   (ColMajor).  ELEM-LLVM is the tensor's element type for the GEP and defaults to f32.

   Endeavour 155 Step 4: the flat offset is computed as BASE PLUS DELTA rather than from scratch.
   Each origin arrives as (tile-base + compile-time-fragment-index) * extent, so

       flat = (tb_r*ext_r)*s0 + (tb_c*ext_c)*s1   +   (fr*ext_r)*s0 + (fc*ext_c)*s1

   The first bracket is identical for every fragment of the tile and collapses to one computation;
   each multiply in the second has a compile-time constant operand, which IGC strength-reduces to
   shifts.  Xe has no native 64-bit multiply, so the runtime-by-runtime products in the first
   bracket are the expensive ones -- and there are now two per TILE instead of two per FRAGMENT.

   When an origin does not have that shape the split degrades to (origin, 0) and this emits exactly
   what it always did."
  (let* ((elem (or elem-llvm (llvm-float-type)))
         (i64 (crisp.llvm-bindings::llvm-int64-type))
         (storage (llvm-build-extract-value builder tensor-val 0 "coop_storage"))
         (base    (llvm-build-extract-value builder storage 0 "coop_base"))
         (strides (llvm-build-extract-value builder tensor-val 2 "coop_strides"))
         (s0 (llvm-build-extract-value builder strides 0 "coop_s0"))
         (s1 (llvm-build-extract-value builder strides 1 "coop_s1"))
         (stride (if (= layout 0) s0 s1)))
    (multiple-value-bind (row-base row-delta) (%coop-split-origin builder orow)
      (multiple-value-bind (col-base col-delta) (%coop-split-origin builder ocol)
        (let* ((off0 (llvm-build-mul builder row-base s0 "coop_off0"))
               (off1 (llvm-build-mul builder col-base s1 "coop_off1"))
               (flat (llvm-build-add builder off0 off1 "coop_flat"))
               ;; The deltas are compile-time element counts, so these multiply a runtime stride by
               ;; a CONSTANT -- strength-reducible, unlike the runtime-by-runtime products above.
               (flat (if (zerop row-delta)
                         flat
                         (llvm-build-add builder flat
                                         (llvm-build-mul builder (llvm-const-int i64 row-delta nil)
                                                         s0 "coop_dr")
                                         "coop_flat_r")))
               (flat (if (zerop col-delta)
                         flat
                         (llvm-build-add builder flat
                                         (llvm-build-mul builder (llvm-const-int i64 col-delta nil)
                                                         s1 "coop_dc")
                                         "coop_flat_c"))))
          (log:debug "coop addr: row-delta=~a col-delta=~a hoisted=~a"
                     row-delta col-delta (or (/= row-delta 0) (/= col-delta 0)))
          (cffi:with-foreign-object (idx :pointer 1)
            (setf (cffi:mem-aref idx :pointer 0) flat)
            (values (llvm-build-gep2 builder elem base idx 1 "coop_elem_ptr") stride)))))))

;; overlays/crisp-compiler-overlay.lisp  (156 Step 1: %coop-mma becomes a lowering-dispatched protocol)
(defgeneric %coop-mma-impl (lowering builder module a-val b-val c-val elem-llvm m n k)
  (:documentation "Emit one multiply-accumulate over three fragments.

   Dispatched on the active MMA lowering; see *mma-lowering*."))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 204 -- integer cooperative-matrix MMA: operand signs
;;;; See tests/spec/204-integer-mma/integer-mma.md.
;;;; ----------------------------------------------------------------------

(defvar *coop-mma-signs* 0
  "The signedness bits of the MulAdd operands mask for the multiply being emitted: A 1, B 2, C 4,
   Result 8.  LLVM integer types carry no sign, so the Crisp types have to supply them.")

(defun %coop-sign-mask (a-node b-node c-node)
  "The MatrixA/B/C/ResultSignedComponentsKHR bits for this multiply, from the operands' Crisp types."
  (flet ((signed-p (node)
           (let ((ty (semantic-node-type node)))
             (and (consp ty) (eq (first ty) 'coop-matrix) (%elem-signed-p (second ty))))))
    (let ((mask (logior (if (signed-p a-node) 1 0)
                        (if (signed-p b-node) 2 0)
                        (if (signed-p c-node) 12 0))))
      (log:debug "%coop-sign-mask: ~a" mask)
      mask)))

(defmethod %coop-mma-impl ((lowering (eql :coop-matrix)) builder module a-val b-val c-val elem-llvm m n k)
  (declare (ignorable lowering))
  "Emit CooperativeMatrixMulAddKHR(A, B, C, <operands>) -> the MxN accumulator coop matrix.

   Operand types come from the ACTUAL VALUES via LLVMTypeOf, so the declaration cannot drift from
   what is passed (Endeavour 155, Phase 1).

   THE OPERANDS MASK.  0 for f32/tf32 and for fp16, whose component type already says what it is.
   0x40 (MatrixAAndBBFloat16ComponentsINTEL) when A and B are 16-bit INTEGER matrices, which is
   how Intel represents bf16 — an integer type cannot say 'bfloat' on its own, so the bit says it.

   DETECTION READS THE TYPE, IT DOES NOT REBUILD IT.  The first attempt compared A against a
   freshly constructed (%coop-type i16 m k 0), which failed for a reason worth recording: this
   function's M/N/K come from a caller that computes them with an UNTYPED (%spv-mma-shape) —
   src/mma.lisp:653 — so K is the tf32 8 even when the operands are 16-bit and K is really 16.
   Those arguments are otherwise unused here (the types come from the values), so the wrong shape
   is harmless to codegen and was harmless to fp16; it only defeated a check that trusted it.
   Printing the type and reading its component is exact and depends on nothing else."
  (declare (ignorable elem-llvm m n k))
  (let* ((a-ty (crisp.llvm-bindings::llvm-type-of a-val))
         (b-ty (crisp.llvm-bindings::llvm-type-of b-val))
         (c-ty (crisp.llvm-bindings::llvm-type-of c-val))
         (i32  (crisp.llvm-bindings::llvm-int32-type))
         (a-str (crisp.llvm-bindings::llvm-print-type-to-string a-ty))
         (bf16-p (and (eq *target-backend* :spirv)
                      a-str
                      (search ", i16," a-str)))
         (operands (logior (if bf16-p #x40 0) *coop-mma-signs*)))
    (%coop-call builder module "__spirv_CooperativeMatrixMulAddKHR"
                c-ty (list a-ty b-ty c-ty i32)
                (list a-val b-val c-val (crisp.llvm-bindings::llvm-const-int i32 operands nil)))))

;; overlays/crisp-compiler-overlay.lisp  (156 Step 1: %emit-per-frag-block-load becomes a lowering-dispatched protocol)
(defgeneric %emit-per-frag-block-load-impl (lowering src entry coords)
  (:documentation "Source-to-source expansion of (load-tile SRC <register-tile> COORDS)
   into per-fragment loads.  This one is at a different altitude from the others -- it rewrites
   Crisp forms rather than emitting LLVM -- but WHICH load form to emit is a lowering decision, so
   it belongs to the same protocol.

   Dispatched on the active MMA lowering; see *mma-lowering*."))



(defmethod %emit-per-frag-block-load-impl ((lowering (eql :coop-matrix)) src entry coords)
  (declare (ignorable lowering))
  "Endeavor 142 — per-fragment expansion of (load-tile SRC <register-tile> COORDS).

   Endeavour 155 Step 2b: when the tile is WARP-SLICED, each warp loads only its own rows (:a) or
   columns (:b), at global coordinates offset by its grid position.

   The per-warp offset is RUNTIME-ADDRESSED (one arm), not a static per-warp switch.  See the
   overlay comment above: the static form miscomputes on IGC >= 2.38 and costs 6x the loads."
  (destructuring-bind (m n syms &optional (n-true 1) (first-true 0) (operand :acc)) (cdr entry)
    (declare (ignore n-true))
    (let ((cl (find-package :crisp-language)))
      (destructuring-bind (fr . fc) (%frag-mn-for-operand operand (%register-tile-elem-of (first entry)))
        (let* ((frag-fn (ecase operand
                          (:a (intern "LOAD-FRAGMENT-A" cl))
                          (:b (intern "LOAD-FRAGMENT-B" cl))
                          (:acc (error 'crisp-compiler-error
                                  :message "load-tile into an accumulator register-tile is not supported (only :operand :a / :b tiles are load targets)."
                                  :source-location nil))))
               (to-int  (intern "TO-INT" cl))
               (n-rows  (floor m fr))
               (n-cols  (floor n fc))
               (gy      (first coords))
               (gx      (second coords))
               (slice   (%warp-slice-extent entry operand))
               (grid    *warp-grid*))
          (flet ((one (idx row col)
                   `(set! ,(nth idx syms)
                          (,frag-fn ,src
                                    ((+ (* (,to-int ,gy) ,n-rows) ,row)
                                     (+ (* (,to-int ,gx) ,n-cols) ,col))))))
            (if (not (and slice grid))
                `(progn
                   ,@(loop for ri below n-rows append
                           (loop for ci below n-cols
                                 for idx = (+ (* ri n-cols) ci)
                                 collect (one idx ri ci))))
                (let* ((progn-sym (intern "PROGN" cl))
                       (let-sym   (intern "LET" cl))
                       (plus-sym  (intern "+" cl))
                       (minus-sym (intern "-" cl))
                       (div-sym   (intern "/" cl))
                       (times-sym (intern "*" cl))
                       (warp-id   (intern "WARP-ID" cl))
                       (gn        (cdr grid))
                       (wp        (gensym "WP"))
                       (sl        (gensym "SL"))
                       ;; The warp's slice ORIGIN in fragments: sl*slice.  Hoisted into its own
                       ;; binding so all fragments share the multiply rather than repeating it.
                       (org       (gensym "ORG")))
                  `(,let-sym ((,wp (,minus-sym (,to-int (,warp-id)) ,first-true)))
                     ;; 156 Phase 1: INTEGER / and - , not FLOOR/MOD.
                     ;;
                     ;; (intern "FLOOR" :crisp-language) resolves to CRISP.COMPILER:FLOOR, which
                     ;; returns a FLOAT -- %emit-per-frag-store already documents that and moved
                     ;; to / and - for its addresses.  (intern "MOD" :crisp-language) is worse:
                     ;; MOD does not exist there at all, so the intern MINTS a fresh symbol with
                     ;; no operator behind it.
                     ;;
                     ;; This now feeds an ADDRESS, not a comparison.  Under the old if-chain a
                     ;; wrong selector merely picked an arm; here it displaces every load, so the
                     ;; integer forms are load-bearing in the same way %emit-per-frag-store says
                     ;; they are for the store.
                     (,let-sym ((,sl ,(if (eq operand :a)
                                          `(,div-sym ,wp ,gn)
                                          `(,minus-sym ,wp (,times-sym (,div-sym ,wp ,gn) ,gn)))))
                       (,let-sym ((,org (,times-sym ,sl ,slice)))
                         (,progn-sym
                           ,@(if (eq operand :a)
                                 (loop for lr below slice append
                                       (loop for ci below n-cols
                                             for idx = (+ (* lr n-cols) ci)
                                             collect (one idx `(,plus-sym ,org ,lr) ci)))
                                 (loop for ri below n-rows append
                                       (loop for lc below slice
                                             for idx = (+ (* ri slice) lc)
                                             collect (one idx ri `(,plus-sym ,org ,lc)))))))))))))))))

(defun %xe-native-subgroup-width ()
  "The subgroup width :xe-native fragments are laid out for.  Refuses anything but 16: the whole
   per-lane shape below assumes it, and endeavour 156 Phase 0 pins the kernel's SubgroupSize to the
   profile's :simd-width, so a mismatch here would be a real inconsistency rather than a preference."
  (let* ((profile (active-hardware-profile))
         (w (or (and profile (getf profile :simd-width)) 16)))
    (unless (= w 16)
      (error 'crisp-compiler-error
        :message (format nil "mma-lowering :xe-native is defined for a subgroup width of 16, but the active hardware profile declares :simd-width ~a.  The fragment layout (A <8 x i16>, B <8 x i32>, C <8 x float>) is derived from that width, so Crisp refuses rather than emitting a layout it cannot justify." w)
        :source-location nil))
    w))

(defmethod %coop-fill-impl ((lowering (eql :xe-native)) builder module init-val elem-llvm rows cols use)
  (declare (ignorable lowering builder module))
  "Materialise an :xe-native fragment.

   Only a ZERO init is supported, and a non-zero one is refused rather than approximated.  Splatting
   a non-zero value would require knowing how the scalar is encoded in a lane -- bf16's top 16 bits
   for A and B, a plain float for the accumulator -- and getting that wrong yields a kernel that
   runs and computes garbage, which no round-trip test can catch (endeavour 145).  Every register
   tile Crisp emits today initialises to 0.0, so this refuses nothing that exists."
  (let ((ty (%coop-type-impl :xe-native elem-llvm rows cols use)))
    (unless (and init-val (crisp.llvm-bindings::llvm-is-null init-val))
      (error 'crisp-compiler-error
        :message "mma-lowering :xe-native currently supports only a zero fragment init.  A non-zero splat needs the per-lane encoding of the initial value, and an incorrect encoding produces a kernel that runs and is silently wrong."
        :source-location nil))
    (crisp.llvm-bindings::llvm-const-null ty)))

;;;; ============================================================================
;;;; Endeavour 156 Step 2, part 2 — THE LOAD PATH, and the interface change it forces.
;;;;
;;;; %coop-load/%coop-store took a PRE-OFFSET pointer plus a stride, with %coop-tensor-ptr+stride
;;;; folding the tile coordinates into the pointer first.  %block-prefetch gets away with describing
;;;; the surface AS the block -- base = that pointer, MemW/H = block dims, Coord = <0,0> -- because,
;;;; as its own docstring says, prefetch operands are "perf hints, not correctness."
;;;;
;;;; A LOAD has no such licence.  MemoryWidth and MemoryPitch are in BYTES with a 64-byte hardware
;;;; minimum, and a 16-column bf16 block is 32 bytes.  The surface must be the REAL tensor, with the
;;;; tile selected by Coordinate.  So the coordinates must survive to the load; ptr+stride destroys
;;;; them one step too early.  The choke points now take the tensor plus unfolded origins, and
;;;; :coop-matrix does its own ptr+stride internally -- bit-for-bit what it did before.
;;;;
;;;; THE B OPERAND IS THE DETAIL THAT MATTERS.  DPAS requires B VNNI-PACKED, which is a DIFFERENT
;;;; INSTRUCTION -- Subgroup2DBlockLoadTransformINTEL, not the plain load.  SYCL-TLA uses exactly
;;;; that split (`..._flat_transform_u16_k16` for B, plain `..._flat_u16_m8k16v1` for A).  Using the
;;;; plain load for both would compile, run, and produce garbage -- and per endeavour 145 no
;;;; load/store round-trip can detect a wrong fragment layout.  Only an on-metal MMA_CORRECT can.
;;;; ============================================================================
(defgeneric %coop-load-impl (lowering builder module tensor-val orow ocol elem-llvm rows cols use layout)
  (:documentation "Load one MMA fragment of TENSOR-VAL whose element origin is (OROW, OCOL).
   Dispatched on the active MMA lowering; see *mma-lowering*."))

(defgeneric %coop-store-impl (lowering builder module tensor-val matrix-val orow ocol elem-llvm rows cols use layout)
  (:documentation "Store MATRIX-VAL into TENSOR-VAL at element origin (OROW, OCOL).
   Dispatched on the active MMA lowering; see *mma-lowering*."))




(defun %cache-control-spec ()
  "Parse CRISP_CACHE_CONTROL into a list of (CACHE-LEVEL . LOAD-CACHE-CONTROL) pairs for
   CacheControlLoadINTEL, or NIL when unset/unrecognised (meaning: emit no decoration, which
   is Crisp's historical behaviour of letting the driver choose)."
  (let ((v (uiop:getenv "CRISP_CACHE_CONTROL")))
    (when (and v (plusp (length v)))
      (let ((k (string-downcase (string-trim " " v))))
        (cond ((string= k "l1c_l3c")   '((0 . 1) (1 . 1)))
              ((string= k "l1s_l3c")   '((0 . 2) (1 . 1)))
              ((string= k "l1uc_l3c")  '((0 . 0) (1 . 1)))
              ((string= k "l1c_l3uc")  '((0 . 1) (1 . 0)))
              (t (log:warn "CRISP_CACHE_CONTROL=~a not recognised; emitting no cache-control decoration.  Known: l1c_l3c l1s_l3c l1uc_l3c l1c_l3uc" v)
                 nil))))))

;; src/codegen.lisp
(defun %attach-cache-control-load (ptr module)
  "Decorate PTR with CacheControlLoadINTEL for each (level . control) in %CACHE-CONTROL-SPEC.

   Emits, in LLVM IR terms, `!spirv.Decorations !{!{i32 6442, i32 LEVEL, i32 CONTROL}, ...}`
   on the pointer-producing instruction; SPIRV-LLVM-Translator turns each inner node into an
   OpDecorate CacheControlLoadINTEL.  6442 is the decoration's SPIR-V token.

   GUARDED WITH LLVMIsAInstruction for the BUG 033 reason: LLVM's IRBuilder constant-folds, so
   a `ptr` that came out of folding may be a Constant rather than an Instruction, and
   LLVMSetMetadata is an unchecked unwrap<Instruction> that would corrupt or crash rather than
   report.  A non-instruction pointer is simply left undecorated.

   Returns PTR either way so it can be used inline."
  (let ((spec (%cache-control-spec)))
    (when (and spec ptr (not (cffi:null-pointer-p ptr))
               (not (cffi:null-pointer-p (crisp.llvm-bindings::llvm-is-a-instruction ptr))))
      (let* ((ctx  (crisp.llvm-bindings::llvm-get-module-context module))
             (i32  (crisp.llvm-bindings::llvm-int32-type))
             (kind "spirv.Decorations")
             (kind-id (crisp.llvm-bindings::llvm-get-md-kind-id-in-context
                       ctx kind (length kind)))
             (inner
               (mapcar
                (lambda (pair)
                  (cffi:with-foreign-object (ops :pointer 3)
                    (loop for w in (list 6442 (car pair) (cdr pair))
                          for i from 0
                          do (setf (cffi:mem-aref ops :pointer i)
                                   (crisp.llvm-bindings::llvm-value-as-metadata
                                    (crisp.llvm-bindings::llvm-const-int i32 w nil))))
                    (crisp.llvm-bindings::llvm-md-node-in-context2 ctx ops 3)))
                spec)))
        (cffi:with-foreign-object (outer :pointer (length inner))
          (loop for md in inner for i from 0
                do (setf (cffi:mem-aref outer :pointer i) md))
          (let ((node (crisp.llvm-bindings::llvm-md-node-in-context2
                       ctx outer (length inner))))
            (crisp.llvm-bindings::llvm-set-metadata
             ptr kind-id (crisp.llvm-bindings::llvm-metadata-as-value ctx node))
            (log:debug "cache-control: decorated coop load pointer with ~a (~{~a~^ ~})"
                       (uiop:getenv "CRISP_CACHE_CONTROL")
                       (mapcar (lambda (p) (format nil "L~d=~d" (car p) (cdr p))) spec))))))
    ptr))

;; src/codegen.lisp  (REPLACES the :coop-matrix method of %coop-load-impl -- adds the
;; cache-control decoration on the folded pointer; behaviour is IDENTICAL when
;; CRISP_CACHE_CONTROL is unset, which is how every shipped kernel builds.)
(defmethod %coop-load-impl ((lowering (eql :coop-matrix)) builder module tensor-val orow ocol elem-llvm rows cols use layout)
  (declare (ignorable lowering))
  "Fold the origin into a pointer, optionally decorate it with CacheControlLoadINTEL, then
   CooperativeMatrixLoadKHR."
  (multiple-value-bind (ptr stride-val)
      (%coop-tensor-ptr+stride builder tensor-val orow ocol layout elem-llvm)
    (%attach-cache-control-load ptr module)
    (let ((i32 (crisp.llvm-bindings::llvm-int32-type))
          (i64 (crisp.llvm-bindings::llvm-int64-type))
          (as  (%ptr-as ptr)))
      (%coop-call builder module
                  (format nil "__spirv_CooperativeMatrixLoadKHR_~d_~d_~d_as~d" use rows cols as)
                  (%coop-type elem-llvm rows cols use)
                  (list (%coop-ptr-type as) i32 i64 i32)
                  (list ptr
                        (crisp.llvm-bindings::llvm-const-int i32 layout nil)
                        stride-val
                        (crisp.llvm-bindings::llvm-const-int i32 0 nil))))))



(defmethod %coop-store-impl ((lowering (eql :coop-matrix)) builder module tensor-val matrix-val orow ocol elem-llvm rows cols use layout)
  (declare (ignorable lowering))
  "Unchanged behaviour: fold the origin into a pointer, then CooperativeMatrixStoreKHR."
  (multiple-value-bind (ptr stride-val)
      (%coop-tensor-ptr+stride builder tensor-val orow ocol layout elem-llvm)
    (let ((i32 (crisp.llvm-bindings::llvm-int32-type))
        (i64 (crisp.llvm-bindings::llvm-int64-type))
        (as  (%ptr-as ptr)))
    (%coop-call builder module
                (format nil "__spirv_CooperativeMatrixStoreKHR_~d_~d_~d_as~d" use rows cols as)
                (crisp.llvm-bindings::llvm-void-type)
                (list (%coop-ptr-type as) (%coop-type elem-llvm rows cols use) i32 i64 i32)
                (list ptr matrix-val
                      (crisp.llvm-bindings::llvm-const-int i32 layout nil)
                      stride-val
                      (crisp.llvm-bindings::llvm-const-int i32 0 nil))))))

(defun %xe-surface (builder tensor-val elem-bytes)
  "The REAL surface of TENSOR-VAL, as the 2D block instructions want it:
   (values base-ptr memory-width-bytes memory-height-rows memory-pitch-bytes).

   Tensor layout: field 0 = parent storage {ptr,i64}, field 2 = strides, field 3 = extents.
   Width and pitch are BYTES -- that is what carries the 64-byte hardware minimum, and it is why
   the block cannot be passed off as its own surface the way %block-prefetch does."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (i64 (crisp.llvm-bindings::llvm-int64-type))
         (eb  (llvm-const-int i64 elem-bytes nil))
         (storage (llvm-build-extract-value builder tensor-val 0 "xe_storage"))
         (base    (llvm-build-extract-value builder storage 0 "xe_base"))
         (strides (llvm-build-extract-value builder tensor-val 2 "xe_strides"))
         (extents (llvm-build-extract-value builder tensor-val 3 "xe_extents"))
         (s0 (llvm-build-extract-value builder strides 0 "xe_s0"))
         (e0 (llvm-build-extract-value builder extents 0 "xe_e0"))
         (e1 (llvm-build-extract-value builder extents 1 "xe_e1")))
    (values base
            (llvm-build-trunc builder (llvm-build-mul builder e1 eb "xe_w64") i32 "xe_w")
            (llvm-build-trunc builder e0 i32 "xe_h")
            (llvm-build-trunc builder (llvm-build-mul builder s0 eb "xe_p64") i32 "xe_p"))))

(defun %xe-coord (builder orow ocol)
  "The <2 x i32> Coordinate for a 2D block access: x = column, y = row, both in ELEMENTS."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (v2  (crisp.llvm-bindings::llvm-vector-type i32 2))
         (x   (llvm-build-trunc builder ocol i32 "xe_cx"))
         (y   (llvm-build-trunc builder orow i32 "xe_cy"))
         (v0  (crisp.llvm-bindings::llvm-const-null v2))
         (v1  (crisp.llvm-bindings::llvm-build-insert-element
               builder v0 x (llvm-const-int i32 0 nil) "xe_c0")))
    (crisp.llvm-bindings::llvm-build-insert-element
     builder v1 y (llvm-const-int i32 1 nil) "xe_c1")))

(defmethod %coop-load-impl ((lowering (eql :xe-native)) builder module tensor-val orow ocol elem-llvm rows cols use layout)
  (declare (ignorable lowering layout))
  "Load an :xe-native fragment with a 2D block load.

   USE 1 (the B operand) takes the TRANSFORM variant, which is what VNNI-packs it for DPAS.  A and
   the accumulator take the plain load.  Getting this wrong does not fail to compile -- it computes
   garbage that no round-trip test can see."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (v2i32 (crisp.llvm-bindings::llvm-vector-type i32 2))
         (eb  (%elem-llvm-bytes elem-llvm))
         (vec-ty (%coop-type-impl :xe-native elem-llvm rows cols use))
         (dst (llvm-build-alloca builder vec-ty "xe_frag_slot"))
         (as  (%ptr-as (llvm-build-extract-value
                        builder (llvm-build-extract-value builder tensor-val 0 "xe_st0") 0 "xe_bp")))
         (name (if (= use 1)
                   "__spirv_Subgroup2DBlockLoadTransformINTEL"
                   "__spirv_Subgroup2DBlockLoadINTEL")))
    (multiple-value-bind (base mem-w mem-h pitch) (%xe-surface builder tensor-val eb)
      (log:debug "xe-native load: use=~a ~ax~a elem-bytes=~a via ~a" use rows cols eb name)
      (%coop-call builder module name (crisp.llvm-bindings::llvm-void-type)
                  (list i32 i32 i32 i32 (%coop-ptr-type as) i32 i32 i32 v2i32 (%coop-ptr-type 0))
                  (list (llvm-const-int i32 eb nil)     ; ElementSize (bytes)
                        (llvm-const-int i32 cols nil)   ; BlockWidth  (elements)
                        (llvm-const-int i32 rows nil)   ; BlockHeight (rows)
                        (llvm-const-int i32 1 nil)      ; BlockCount
                        base mem-w mem-h pitch
                        (%xe-coord builder orow ocol)
                        dst)))
    (llvm-build-load2 builder vec-ty dst "xe_frag")))

(defmethod %coop-store-impl ((lowering (eql :xe-native)) builder module tensor-val matrix-val orow ocol elem-llvm rows cols use layout)
  (declare (ignorable lowering layout))
  "Store an :xe-native accumulator fragment with a 2D block store.  The value is spilled to an
   alloca first because the instruction takes a SOURCE POINTER, not a value."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (v2i32 (crisp.llvm-bindings::llvm-vector-type i32 2))
         (eb  (%elem-llvm-bytes elem-llvm))
         (vec-ty (crisp.llvm-bindings::llvm-type-of matrix-val))
         (src (llvm-build-alloca builder vec-ty "xe_out_slot"))
         (as  (%ptr-as (llvm-build-extract-value
                        builder (llvm-build-extract-value builder tensor-val 0 "xe_st1") 0 "xe_bp1"))))
    (llvm-build-store builder matrix-val src)
    (multiple-value-bind (base mem-w mem-h pitch) (%xe-surface builder tensor-val eb)
      (log:debug "xe-native store: use=~a ~ax~a elem-bytes=~a" use rows cols eb)
      (%coop-call builder module "__spirv_Subgroup2DBlockStoreINTEL"
                  (crisp.llvm-bindings::llvm-void-type)
                  (list i32 i32 i32 i32 (%coop-ptr-type 0) (%coop-ptr-type as) i32 i32 i32 v2i32)
                  (list (llvm-const-int i32 eb nil)
                        (llvm-const-int i32 cols nil)
                        (llvm-const-int i32 rows nil)
                        (llvm-const-int i32 1 nil)
                        src base mem-w mem-h pitch
                        (%xe-coord builder orow ocol))))
    nil))

(defmethod %coop-tensor-ptr+stride-impl ((lowering (eql :xe-native)) builder tensor-val orow ocol layout &optional elem-llvm)
  (declare (ignorable lowering))
  "Prefetch still wants a pointer, and a cache hint does not care which lowering asked for it, so
   :xe-native reuses the :coop-matrix computation verbatim rather than duplicating it."
  (%coop-tensor-ptr+stride-impl :coop-matrix builder tensor-val orow ocol layout elem-llvm))

(defun %xe-note-operand-elem (kind)
  "Record the operand element KIND for this kernel, refusing a disagreement.

   The multiply's operand mask names A and B together, so two different 16-bit float encodings in
   one kernel have no correct mask.  Refusing is the only honest answer."
  (when kind
    (cond
      ((null *xe-native-operand-elem*) (setf *xe-native-operand-elem* kind))
      ((eq *xe-native-operand-elem* kind) kind)
      (t (error 'crisp-compiler-error
           :message (format nil "mma-lowering :xe-native: this kernel mixes ~(~a~) and ~(~a~) MMA operands.  SubgroupMatrixMultiplyAccumulateINTEL takes ONE operand mask describing both A and B, so there is no correct mask for a mixture."
                            *xe-native-operand-elem* kind)
           :source-location nil))))
  kind)

(defmethod %coop-type-impl ((lowering (eql :xe-native)) elem-llvm rows cols use)
  (declare (ignorable lowering))
  "An :xe-native fragment is a CONCRETE vector, not an opaque cooperative matrix.

   Each lane holds rows*cols/16 of the matrix.  USE follows the SPIR-V cooperative-matrix roles the
   rest of Crisp already speaks: 0 = A, 1 = B, 2 = accumulator.

     A   (8x16 of 16-bit)   -> 128/16 =  8            -> <8 x i16>
     B   (16x16 of 16-bit)  -> 256/16 = 16 elements   -> packed two per i32 -> <8 x i32>
     acc (8x16 of f32)      -> 128/16 =  8            -> <8 x float>

   B is the only one whose element count and vector width differ, because the instruction wants its
   16-bit values packed.

   Building an A or B fragment also RECORDS the operand element kind, because this is the earliest
   point at which it is known and the multiply cannot recover it later."
  (let* ((w (%xe-native-subgroup-width))
         (per-lane (floor (* rows cols) w)))
    (when (zerop per-lane)
      (error 'crisp-compiler-error
        :message (format nil "mma-lowering :xe-native: a ~ax~a fragment does not divide across a subgroup of ~a." rows cols w)
        :source-location nil))
    (when (member use (list 0 1))
      (%xe-note-operand-elem (%xe-native-elem-kind elem-llvm)))
    (ecase use
      (0 (crisp.llvm-bindings::llvm-vector-type (crisp.llvm-bindings::llvm-int16-type) per-lane))
      (1 (crisp.llvm-bindings::llvm-vector-type (crisp.llvm-bindings::llvm-int32-type)
                                                (max 1 (floor per-lane 2))))
      (2 (crisp.llvm-bindings::llvm-vector-type (llvm-float-type) per-lane)))))

(defmethod %coop-mma-impl ((lowering (eql :xe-native)) builder module a-val b-val c-val elem-llvm m n k)
  (declare (ignorable lowering elem-llvm m n k))
  "Emit SubgroupMatrixMultiplyAccumulateINTEL(16, A, B, C, <mask>) -> D.

   K is fixed at 16 rather than taken from the K argument: that argument reaches here from an
   UNTYPED (%spv-mma-shape) and is the tf32 8 even when the operands are 16-bit.  :xe-native accepts
   only 16-bit elements, for which K is 16 by construction.

   ELEM-LLVM is ignored because the call site passes (llvm-float-type) unconditionally -- the
   accumulator's type, not the operands'.  The operand kind comes from *xe-native-operand-elem*,
   recorded when the A/B fragment types were built."
  (let* ((kind (or *xe-native-operand-elem*
                   (error 'crisp-compiler-error
                     :message "mma-lowering :xe-native: no A/B fragment type was built before this multiply, so the operand element kind (bf16 vs fp16) is unknown.  The operand mask distinguishes them and cannot be guessed."
                     :source-location nil)))
         (i32  (crisp.llvm-bindings::llvm-int32-type))
         (c-ty (crisp.llvm-bindings::llvm-type-of c-val))
         (a-ty (crisp.llvm-bindings::llvm-type-of a-val))
         (b-ty (crisp.llvm-bindings::llvm-type-of b-val))
         (operands (ecase kind
                     (:bf16 +xe-native-operands-bf16+)
                     (:fp16 +xe-native-operands-fp16+))))
    (log:debug "xe-native mma: kind=~a operands=#x~x A=~a B=~a C=~a"
               kind operands
               (crisp.llvm-bindings::llvm-print-type-to-string a-ty)
               (crisp.llvm-bindings::llvm-print-type-to-string b-ty)
               (crisp.llvm-bindings::llvm-print-type-to-string c-ty))
    (%coop-call builder module "__spirv_SubgroupMatrixMultiplyAccumulateINTEL"
                c-ty (list i32 a-ty b-ty c-ty i32)
                (list (llvm-const-int i32 16 nil)
                      a-val b-val c-val
                      (llvm-const-int i32 operands nil)))))

(defun %xe-native-elem-kind (elem-llvm)
  "Classify a fragment element type as :bf16, :fp16, or refuse.

   Both reach the instruction as raw 16-bit lanes, so the vector type cannot tell them apart -- only
   the operand mask does (0x3000 vs 0xC00), and it must be right or the kernel runs and is wrong.

   WHAT ARRIVES HERE, AND WHY IT IS NOT `bfloat`.  Endeavour 155 swapped llvm-bfloat-type's
   symbol-function on the SPIR-V backend so that a bf16 element becomes **i16** before it reaches
   any of this: Intel encodes a bf16 cooperative matrix as raw 16-bit integers, and emitting a real
   `bfloat` needs SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement.  So by
   the time a fragment type is built, bf16 already looks like i16 and only fp16 still says `half`.

   `bfloat` is still accepted, because the rewrite is backend-conditional and a non-SPIR-V path
   would deliver the real thing.

   THE ONE AMBIGUITY, recorded so it is not discovered the hard way: a genuine 16-bit INTEGER matrix
   would also arrive as i16 and be misread as bf16.  Crisp has no int16 MMA today -- the integer
   shapes in the BMG profile are int8 (8 16 32) -- so nothing is currently misclassified.  When
   int16 MMA arrives, this must be given the Crisp-level element type instead of the LLVM one."
  (let ((s (and elem-llvm (crisp.llvm-bindings::llvm-print-type-to-string elem-llvm))))
    (cond
      ((null s)
       (error 'crisp-compiler-error
         :message "mma-lowering :xe-native: the MMA operand has no element type to classify."
         :source-location nil))
      ((search "bfloat" s) :bf16)
      ((search "half" s)   :fp16)
      ;; See the docstring: on SPIR-V, bf16 has already been rewritten to i16 by endeavour 155.
      ((string= (string-trim " " s) "i16") :bf16)
      (t (error 'crisp-compiler-error
           :message (format nil "mma-lowering :xe-native currently supports bfloat16 and half operands only; got element type ~a.  The instruction takes K=16 and an operand mask that names the 16-bit float encoding, neither of which Crisp can infer for this type"
                            s)
           :source-location nil)))))

;;;; Endeavour 156 — two bf16 gaps surfaced by building the 16-bit chapter ladder.
(defun %bf16-dest-as-i16-p (to-type-name to-llvm-type)
  "T when a cast's DESTINATION is a bfloat16 carried as i16 (the SPIR-V backend, endeavour 155) -- the
   destination-side twin of %bf16-as-i16-p.  Checks both the Crisp type and the LLVM type, so a backend
   that keeps a native bfloat is unaffected."
  (and to-type-name
       (string-equal (string (if (consp to-type-name) (first to-type-name) to-type-name)) "BFLOAT16")
       to-llvm-type
       (let ((s (crisp.llvm-bindings::llvm-print-type-to-string to-llvm-type)))
         (and s (string= (string-trim " " s) "i16")))))

(defun %f32-to-bf16-bits-rne (builder f32-val)
  "Endeavour 186 (BUG 059 / 121): the bfloat16 bit pattern of F32-VAL as an i16, ROUNDED TO NEAREST
   EVEN -- what `fptrunc float to bfloat` gives on a backend with a native bfloat type, so (to-bfloat16 x)
   means the same thing on SPIR-V and PTX.  bfloat16 is the top half of an IEEE f32:
     bits    = bitcast f32 -> i32
     rounded = bits + 0x7FFF + ((bits >> 16) & 1)     ; ties go to the even upper half
     result  = trunc (rounded >> 16) to i16
   A NaN would round into an infinity's pattern, so NaN maps to the canonical quiet NaN 0x7FC0.
   (%coop-coerce-scalar's fill TRUNCATES instead; it only ever encodes 0.0, where the two agree.)"
  (let* ((i32   (crisp.llvm-bindings::llvm-int32-type))
         (i16   (crisp.llvm-bindings::llvm-int16-type))
         (bits  (crisp.llvm-bindings::llvm-build-bit-cast builder f32-val i32 "bf16_bits"))
         (hi    (crisp.llvm-bindings::llvm-build-l-shr builder bits (llvm-const-int i32 16 nil) "bf16_hi"))
         (lsb   (crisp.llvm-bindings::llvm-build-and builder hi (llvm-const-int i32 1 nil) "bf16_lsb"))
         (bias  (llvm-build-add builder lsb (llvm-const-int i32 #x7FFF nil) "bf16_bias"))
         (rnd   (llvm-build-add builder bits bias "bf16_rounded"))
         (top   (crisp.llvm-bindings::llvm-build-l-shr builder rnd (llvm-const-int i32 16 nil) "bf16_top"))
         (enc   (llvm-build-trunc builder top i16 "bf16_rne"))
         (nan-p (crisp.llvm-bindings::llvm-build-fcmp builder crisp.llvm-bindings::+llvm-real-uno+
                                                      f32-val f32-val "bf16_isnan")))
    (crisp.llvm-bindings::llvm-build-select builder nan-p (llvm-const-int i16 #x7FC0 nil) enc "bf16_val")))

(defun %bf16-as-i16-p (val from-type)
  "T when VAL is a bfloat16 that has already been rewritten to the i16 LLVM type.

   Endeavour 155 swaps llvm-bfloat-type's symbol-function on the SPIR-V backend so bf16 becomes i16
   before it reaches codegen -- Intel encodes bf16 matrices as raw 16-bit integers, and a real
   `bfloat` needs SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement.  Any
   code path that still assumes a float-typed value has to notice; this is how it notices.

   Checks BOTH the Crisp type (it must really be bfloat16) and the LLVM type (it must really have
   become i16), so a backend that keeps a native bfloat is unaffected."
  (and from-type
       (string-equal (string from-type) "BFLOAT16")
       val
       (let ((s (crisp.llvm-bindings::llvm-print-type-to-string
                 (crisp.llvm-bindings::llvm-type-of val))))
         (and s (string= (string-trim " " s) "i16")))))

;;;; Endeavour 157 Phase 1 — split workgroup barrier: parse, analyse, lower.
(defun %gen-spirv-split-barrier (builder module phase)
  "Emit one half of a split workgroup barrier.

   PHASE is :arrive -> __spirv_ControlBarrierArriveINTEL, or :wait -> ...WaitINTEL.  Both take the
   same three arguments as the fused __spirv_ControlBarrier and with the same values Crisp already
   uses for (sync-workgroup): Scope=Workgroup(2), MemScope=Workgroup(2),
   Semantics=AcquireRelease(8)|WorkgroupMemory(256) = 264.

   Splitting changes WHEN the rendezvous blocks, not what it orders -- so the memory semantics are
   deliberately identical to the fused form.  A reader comparing the two should see one difference,
   the opcode."
  (let* ((i32 (crisp.llvm-bindings::llvm-int32-type))
         (name (ecase phase
                 (:arrive "__spirv_ControlBarrierArriveINTEL")
                 (:wait   "__spirv_ControlBarrierWaitINTEL"))))
    (log:debug "split barrier: ~a" name)
    (%coop-call builder module name (crisp.llvm-bindings::llvm-void-type)
                (list i32 i32 i32)
                (list (llvm-const-int i32 2 nil)
                      (llvm-const-int i32 2 nil)
                      (llvm-const-int i32 264 nil)))))


;;;; ===========================================================================
;;;; Endeavour 175 — reductions and atomics: codegen and the D7 pinning check.
;;;; ===========================================================================

(defparameter *grad-inheritable-dispatch-keys*
  '(:global-size :local-size :num-groups)
  "The dispatch-declaration keys a _GRAD kernel inherits from its forward twin: LAUNCH GEOMETRY
   only.  Deliberately a whitelist rather than a blacklist -- a new scheduling key added to the
   plist later must not start leaking into derivatives merely because nobody remembered to
   exclude it.  See 152-DSMEM-Cluster/05.")

(defparameter *warp-collective-operator-names*
  '("SHUFFLE" "SHUFFLE-UP" "SHUFFLE-DOWN" "SHUFFLE-XOR"
    "REDUCE-WARP" "REDUCE-WORKGROUP"
    "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"
    "SCAN-WARP" "SCAN-WORKGROUP" "SCAN-VEC" "REDUCE-SEGMENTS"
    "OFFSETS-FROM-FLAGS" "REDUCE-SEGMENTS-BY-FLAGS")
  "Operators whose correctness depends on the warp width the kernel actually runs at.
   reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a
   user writes, and listing them means the scan works whether or not they have been expanded.
   Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.
   Endeavour 228: scan-warp / scan-workgroup / scan-vec / reduce-segments / the flags forms.")

(defun %175-uses-warp-collective-p (x)
  "Syntactic: does X mention a warp collective anywhere?  Walks car and cdr separately so a
   dotted form cannot trip it."
  (labels ((walk (f)
             (cond
               ((and (consp f) (symbolp (car f))
                     (member (symbol-name (car f)) *warp-collective-operator-names*
                             :test #'string=))
                t)
               ((consp f) (or (walk (car f)) (walk (cdr f))))
               (t nil))))
    (walk x)))

(defun %175-fn-uses-warp-collective-p (name)
  "T if the function NAME's own body mentions a warp collective."
  (let ((info (and (hash-table-p *fn-normalized-info*) (gethash name *fn-normalized-info*))))
    (and info (%175-uses-warp-collective-p (getf info :body)))))

(defun %175-reaches-warp-collective-p (kname)
  "T if KNAME, or anything it transitively calls, mentions a warp collective.
   Cycle-safe: a recursive call graph would otherwise not terminate."
  (let ((seen (make-hash-table :test 'eq)))
    (labels ((visit (n)
               (cond
                 ((gethash n seen) nil)
                 (t (setf (gethash n seen) t)
                    (or (%175-fn-uses-warp-collective-p n)
                        (when (hash-table-p *call-graph*)
                          (loop for callee in (gethash n *call-graph*)
                                thereis (and (symbolp callee) (visit callee)))))))))
      (and (visit kname) t))))

(defun %175-check-kernel-warp-collective-pinning (semantic-function pinned-p)
  "BUG 076 / 173 D7, at kernel scope.  Refuses a SPIR-V kernel that reaches a warp collective
   without a pinned subgroup size.

   Keeps the original wording (\"cannot be pinned\"), which 173-shuffles/errors/06 matches on."
  (when (eq *target-backend* :spirv)
    (let* ((kname (semantic-function-name semantic-function))
           (info  (and kname (hash-table-p *fn-normalized-info*)
                       (gethash kname *fn-normalized-info*)))
           ;; Treat an unrecorded function as a kernel: this emitter is only reached for kernels,
           ;; and defaulting the other way would silently skip the guard.
           (entry-p (if info (getf info :entry-point-p) t)))
      (when (and entry-p (not pinned-p) kname
                 (%175-reaches-warp-collective-p kname))
        (error 'crisp-compiler-error
               :message (format nil "kernel ~a uses a warp collective (directly or through a function it calls), but its SPIR-V subgroup size cannot be pinned, so the warp width it would run at is whatever the driver chooses (8, 16 or 32 on Intel) rather than the width this kernel was compiled against. Pinning needs an active hardware profile naming a :simd-width AND a compile-time (local-size :set-to N) whose total is a whole multiple of it. Crisp refuses rather than assuming 32: a reduction written for one width and run at another returns a wrong answer instead of failing."
                                kname)
               :source-location nil)))))

(defun %ptx-membar-gl (builder module)
  "Emits @llvm.nvvm.membar.gl() -- PTX `membar.gl`, a DEVICE-scope memory fence.

   membar.cta only orders memory as seen by other threads in the same CTA, which is precisely not
   the reader in any cross-workgroup publication.  membar.gl orders it for the whole device.
   (.sys, system scope, would also cover the host and peer devices and is more than any current
   Crisp construct needs.)"
  (let* ((fn-name "llvm.nvvm.membar.gl")
         (void-type (llvm-void-type))
         (fn-type   (llvm-function-type void-type (cffi:null-pointer) 0 nil))
         (fn        (%spirv-get-or-create-fn module fn-name void-type
                                             (cffi:null-pointer) 0)))
    (llvm-build-call2 builder fn-type fn (cffi:null-pointer) 0 "")
    (values nil nil)))

(defun %gen-spirv-memory-barrier-workgroup (builder module)
  "Emits @__spirv_MemoryBarrier(i32 2, i32 264) -- Scope=Workgroup(2),
   Semantics=AcquireRelease(8) | WorkgroupMemory(256).

   The device-scope twin passes (1, 520): Scope=Device(1) with CrossWorkgroupMemory(512).  Note
   that %gen-spirv-memory-barrier's own docstring calls that scope \"CrossWorkgroup(1)\" -- a
   misnomer, since 1 is Device in SPIR-V's Scope enum; CrossWorkgroup is a MEMORY SEMANTICS bit
   (512), which is the other operand.  The behaviour was always right; only the name was confusing."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_MemoryBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 2 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (llvm-add-function module fn-name fn-type)
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 2)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0)
                           (llvm-const-int i32-type 2 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1)
                           (llvm-const-int i32-type 264 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 2 "")
    (cffi:foreign-free param-types)
    (cffi:foreign-free args)
    (values nil nil)))

(defun %175-cas-int-width-for (elem-type)
  "The integer width a CAS on ELEM-TYPE must use, or NIL when ELEM-TYPE is already an integer.
   cmpxchg takes no float operands, so a float is reinterpreted at the same bit width."
  (let ((ct (gethash elem-type *crisp-types*)))
    (when (and ct (eq (crisp-type-category ct) :float))
      (let ((name (string-upcase (string elem-type))))
        (cond ((string= name "FLOAT")  32)
              ((string= name "DOUBLE") 64)
              (t (error 'crisp-compiler-error
                        :message (format nil "atomic-cas!: no CAS for element type ~a.  cmpxchg takes integer or pointer operands only, so a float type must be reinterpreted at its own bit width, and only FLOAT (32) and DOUBLE (64) are wired up.  A 16-bit CAS is legal LLVM but no Crisp construct needs one yet."
                                         elem-type)
                        :source-location nil)))))))

(defmethod generate-node-ir ((node semantic-atomic-cas) builder module var-env
                             di-builder di-scope location-map)
  "Generates a cmpxchg for atomic-cas!, yielding either the PRIOR value or the success flag
   according to the node's RESULT-MODE.
   Endeavour 184: monotonic (relaxed) on both success and failure, at DEVICE scope -- see
   %184-device-sync-scope.  Ordering is never implied by an atomic; it comes only from an explicit
   mem-fence.  (Before 184: seq_cst at system scope, which NVPTX lowers to a fence.sc.sys before
   every attempt.)"
  (let* ((target-aref (semantic-atomic-cas-target-node node))
         (mode        (semantic-atomic-cas-result-mode node))
         ;; For :success the node's TYPE is int (the Crisp boolean); the memory element type has
         ;; to come from the target instead.
         (elem-type   (semantic-aref-type target-aref))
         (int-width   (%175-cas-int-width-for elem-type)))
    (multiple-value-bind (aref-val aref-loc ptr)
        (generate-node-ir target-aref builder module var-env di-builder di-scope location-map)
      (declare (ignore aref-val aref-loc))
      (unless ptr
        (error "Compiler error in atomic-cas!: target ~a did not produce an address pointer"
               target-aref))
      (let* ((exp-val (extract-primary-value
                       builder (generate-node-ir (semantic-atomic-cas-expected-node node)
                                                 builder module var-env di-builder di-scope
                                                 location-map)
                       elem-type))
             (des-val (extract-primary-value
                       builder (generate-node-ir (semantic-atomic-cas-desired-node node)
                                                 builder module var-env di-builder di-scope
                                                 location-map)
                       elem-type))
             (int-ty  (and int-width (if (= int-width 64)
                                         (crisp.llvm-bindings::llvm-int64-type)
                                         (crisp.llvm-bindings::llvm-int32-type))))
             ;; A float CAS compares BIT PATTERNS, which is what CAS means -- "has memory changed
             ;; since I read it" is a question about bits, not about numeric equality.  Visible
             ;; consequences: +0.0 and -0.0 do not match, and a NaN never matches itself.  Both
             ;; hold for every hardware float CAS, which is precisely why :success exists.
             (exp-i (if int-ty (llvm-build-bit-cast builder exp-val int-ty "cas_exp_i") exp-val))
             (des-i (if int-ty (llvm-build-bit-cast builder des-val int-ty "cas_des_i") des-val)))
        (log:info "atomic-cas!: elem-type=~a int-width=~a mode=~a" elem-type int-width mode)
        (let ((pair (crisp.llvm-bindings::llvm-build-atomic-cmpxchg-sync-scope
                     builder ptr exp-i des-i
                     2   ;; success: Monotonic (Endeavour 184: relaxed)
                     2   ;; failure: Monotonic
                     (%184-device-sync-scope module))))
          (if (eq mode :success)
              ;; Field 1 is the i1 "swap happened" flag; widen it to Crisp's int.
              (let ((flag (llvm-build-extract-value builder pair 1 "cas_ok")))
                (values (crisp.llvm-bindings::llvm-build-zext
                         builder flag (resolve-type-to-llvm 'int) "cas_ok_i")
                        nil))
              ;; Field 0 is the value that was loaded.
              (let* ((old-i (llvm-build-extract-value builder pair 0 "cas_old"))
                     (old   (if int-ty
                                (llvm-build-bit-cast builder old-i
                                                     (resolve-type-to-llvm elem-type) "cas_old_f")
                                old-i)))
                (values old nil))))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 208 -- tcgen05 lowering: tensor memory, descriptors, MMA issue, loads, TMA store, block scaling
;;;; See tests/spec/208-tcgen05/tcgen05.md.
;;;; ----------------------------------------------------------------------

(defun %208-asm (builder asm &optional (constraints "~{memory}") ret-type ptypes args)
  "Endeavour 208.  One side-effecting inline-asm statement (void unless RET-TYPE)."
  (%build-inline-asm-call builder (or ret-type (llvm-void-type)) ptypes args asm constraints))

(defun %208-if (builder test thunk &optional (label "tc"))
  "Endeavour 208.  if (TEST) { THUNK } -- a then block and a merge block; the builder ends in the merge."
  (let* ((fn    (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (then  (llvm-append-basic-block fn (format nil "~a_then" label)))
         (merge (llvm-append-basic-block fn (format nil "~a_merge" label))))
    (llvm-build-cond-br builder test then merge)
    (llvm-position-builder-at-end builder then)
    (funcall thunk)
    (llvm-build-br builder merge)
    (llvm-position-builder-at-end builder merge)))

(defun %208-linear-tid (builder module)
  "Endeavour 208.  The thread's linear index in the workgroup, i32."
  (let ((v (generate-node-ir (make-semantic-gpu-builtin :builtin-name :get-local-linear-id
                                                        :dimension nil :type 'ulong)
                             builder module nil nil nil nil)))
    (llvm-build-trunc builder v (llvm-int32-type) "tc_tid")))

(defun %208-shared-global (module name llvm-type)
  "Endeavour 208.  The addrspace(3) global NAME, created (undef, internal, 16-byte aligned) on first use."
  (let ((g (llvm-get-named-global module name)))
    (if (and g (not (cffi:null-pointer-p g)))
        g
        (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace module llvm-type name 3)))
          (crisp.llvm-bindings:llvm-set-initializer g (llvm-get-undef llvm-type))
          (crisp.llvm-bindings::llvm-set-linkage g 8)      ; internal
          (crisp.llvm-bindings::llvm-set-alignment g 16)
          (log:debug "208: shared global ~a" name)
          g))))

(defun %208-tmem-slot (module)
  "Endeavour 208.  The shared word tcgen05.alloc writes the kernel's tensor-memory address into."
  (%208-shared-global module "__crisp_tmem_slot" (llvm-int32-type)))

(defun %208-sync-mbar-global (module kernel n)
  "Endeavour 208.  KERNEL's [N x i64] mbarriers, one per synchronous accumulate site."
  (%208-shared-global module
                      (format nil "__crisp_tc_mbar_~a"
                              (substitute-if #\_ (lambda (c) (not (alphanumericp c))) (string-downcase kernel)))
                      (if (> n 1) (crisp.llvm-bindings::llvm-array-type (llvm-int64-type) n) (llvm-int64-type))))

(defun %208-pow2-columns (columns)
  "Endeavour 208.  The tcgen05.alloc column count for COLUMNS: a power of two, at least 32."
  (loop for c = 32 then (* c 2) when (>= c columns) return c))

(defun %208-kernel-tc-info (kernel-name)
  "Endeavour 208.  KERNEL-NAME's *tcgen05-kernels* entry when it uses tensor memory on PTX, else NIL."
  (let ((info (gethash (string-upcase (princ-to-string kernel-name)) *tcgen05-kernels*)))
    (and info (eq *target-backend* :ptx) (plusp (getf info :columns 0)) info)))

(defun %208-emit-tmem-prologue (builder module kernel-name)
  "Endeavour 208 (D-208-4).  At kernel entry, for a kernel with tcgen05 accumulators:
     warp 0:   tcgen05.alloc of the kernel's columns (a power of two >= 32) into __crisp_tmem_slot,
               then relinquish_alloc_permit, so a second CTA on the SM is not kept waiting;
     thread 0: mbarrier.init (count 1) of each synchronous site's mbarrier;
     all:      fence::before_thread_sync, bar.sync, fence::after_thread_sync -- the alloc's store
               to shared memory is weak, and this is the ordering the PTX ISA prescribes."
  (let ((info (%208-kernel-tc-info kernel-name)))
    (when info
      (let* ((i32   (llvm-int32-type))
             (ncols (%208-pow2-columns (getf info :columns)))
             (nsync (getf info :sync-sites 0))
             (tid   (%208-linear-tid builder module))
             (slot-addr (llvm-build-ptr-to-int builder (%208-tmem-slot module) i32 "tmem_slot_addr")))
        (log:info "208: kernel ~a allocates ~a tensor-memory columns (~a used), ~a synchronous site~:p"
                  kernel-name ncols (getf info :columns) nsync)
        (%208-if builder (llvm-build-icmp builder +llvm-int-ult+ tid (llvm-const-int i32 32 nil) "tc_is_w0")
                 (lambda ()
                   (%208-asm builder (format nil "tcgen05.alloc.cta_group::1.sync.aligned.shared::cta.b32 [$0], ~d;" ncols)
                             "r,~{memory}" nil (list i32) (list slot-addr))
                   (%208-asm builder "tcgen05.relinquish_alloc_permit.cta_group::1.sync.aligned;"))
                 "tc_alloc")
        (when (plusp nsync)
          (let ((mbar (%208-sync-mbar-global module (getf info :kernel (princ-to-string kernel-name)) nsync)))
            (%208-if builder (llvm-build-icmp builder +llvm-int-eq+ tid (llvm-const-int i32 0 nil) "tc_is_t0")
                     (lambda ()
                       (dotimes (i nsync)
                         (%gen-nvvm-mbarrier-init-shared builder module (%gen-nvvm-mbar-slot-ptr builder mbar i)
                                                         (llvm-const-int i32 1 nil)))
                       (%gen-nvvm-fence-proxy-async-shared builder))
                     "tc_mbar_init")))
        (%208-asm builder "tcgen05.fence::before_thread_sync;")
        (%ptx-barrier builder module)
        (%208-asm builder "tcgen05.fence::after_thread_sync;")))))

(defun %208-emit-tmem-epilogue (builder module kernel-name)
  "Endeavour 208 (D-208-4).  Before ret: every thread's tensor-memory work is ordered before a
   bar.sync (fence::before_thread_sync / bar.sync / fence::after_thread_sync), then warp 0 frees the
   allocation -- all of it must be freed before the kernel exits."
  (let ((info (%208-kernel-tc-info kernel-name)))
    (when info
      (let* ((i32   (llvm-int32-type))
             (ncols (%208-pow2-columns (getf info :columns)))
             (tid   nil))
        (%208-asm builder "tcgen05.fence::before_thread_sync;")
        (%ptx-barrier builder module)
        (%208-asm builder "tcgen05.fence::after_thread_sync;")
        (setf tid (%208-linear-tid builder module))
        (%208-if builder (llvm-build-icmp builder +llvm-int-ult+ tid (llvm-const-int i32 32 nil) "tc_is_w0")
                 (lambda ()
                   (let ((base (llvm-build-load2 builder i32 (%208-tmem-slot module) "tmem_base")))
                     (%208-asm builder (format nil "tcgen05.dealloc.cta_group::1.sync.aligned.b32 $0, ~d;" ncols)
                               "r,~{memory}" nil (list i32) (list base))))
                 "tc_dealloc")))))

(defun %208-smem-desc (builder base-ptr kslice-byte-off)
  "Endeavour 208.  The 64-bit Blackwell shared-memory descriptor (CUTLASS UMMA::SmemDescriptor) of a
   K-major operand under the 128-byte swizzle: start address >> 4 at [0,14), LBO 16 B (enc 1, unused
   when swizzled), SBO 1024 B (enc 64: eight 128-byte rows per swizzle atom) at [32,46), VERSION 1 at
   [46,48) -- the Blackwell marker -- base offset 0, layout SWIZZLE_128B = 2 at [61,64).  The K-slice
   advances the start address by KSLICE-BYTE-OFF (32 bytes per K = 16 slice), as on wgmma.
   NOTE that 2 at [61,64) is the same bit as wgmma's 1 at [62,64): only the version bit differs."
  (let* ((i32 (llvm-int32-type)) (i64 (llvm-int64-type))
         (const-val (logior (ash 1 16) (ash 64 32) (ash 1 46) (ash 2 61)))
         (addr0 (llvm-build-ptr-to-int builder base-ptr i32 "tc_addr"))
         (addr  (if (zerop kslice-byte-off) addr0
                    (llvm-build-add builder addr0 (llvm-const-int i32 kslice-byte-off nil) "tc_addr_k")))
         (sh    (crisp.llvm-bindings::llvm-build-l-shr builder addr (llvm-const-int i32 4 nil) "tc_sh"))
         (msk   (crisp.llvm-bindings::llvm-build-and builder sh (llvm-const-int i32 #x3FFF nil) "tc_start"))
         (st64  (llvm-build-zext builder msk i64 "tc_start64")))
    (crisp.llvm-bindings::llvm-build-or builder st64 (llvm-const-int i64 const-val nil) "tc_desc")))

(defun %208-entry-counter (builder name)
  "Endeavour 208.  An i32 counter alloca'd and zeroed in the entry block (it persists across loop
   iterations).  Returns the alloca; the builder is left where it was."
  (let* ((i32   (llvm-int32-type))
         (saved (llvm-get-insert-block builder))
         (fn    (llvm-get-basic-block-parent saved))
         (entry (crisp.llvm-bindings::llvm-get-entry-basic-block fn))
         (term  (llvm-get-basic-block-terminator entry)))
    (if (cffi:null-pointer-p term)
        (llvm-position-builder-at-end builder entry)
        (crisp.llvm-bindings::llvm-position-builder-before builder term))
    (let ((ctr (llvm-build-alloca builder i32 name)))
      (llvm-build-store builder (llvm-const-int i32 0 nil) ctr)
      (llvm-position-builder-at-end builder saved)
      ctr)))

(defun %208-commit-asm (builder mbar-addr-i32)
  "Endeavour 208.  tcgen05.commit: MBAR arrives (count 1) when every prior tcgen05 op of this thread
   has completed.  Implies fence::before_thread_sync."
  (%208-asm builder "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64 [$0];"
            "r,~{memory}" nil (list (llvm-int32-type)) (list mbar-addr-i32)))

(defun %208-barrier-addr (builder bar-val)
  "Endeavour 208.  A barrier value (i64 of an addrspace(3) mbarrier) as the i32 shared address asm takes."
  (let ((p (llvm-build-int-to-ptr builder bar-val (llvm-pointer-type (llvm-int8-type) 3) "tc_mbar")))
    (llvm-build-ptr-to-int builder p (llvm-int32-type) "tc_mbar_addr")))

(defun %208-tmem-ld32 (builder module taddr)
  "Endeavour 208.  tcgen05.ld.32x32b.x32 + wait::ld at TADDR: a list of 32 i32 values."
  (let* ((i32  (llvm-int32-type))
         (asm  (format nil "tcgen05.ld.sync.aligned.32x32b.x32.b32 {~{$~d~^, ~}}, [$32];~%	tcgen05.wait::ld.sync.aligned;"
                       (loop for i below 32 collect i)))
         (cons (format nil "~{~a~^,~},r,~~{memory}" (loop repeat 32 collect "=r")))
         (call (%build-inline-asm-call builder (%wgmma-struct-of-regs module i32 32) (list i32) (list taddr) asm cons)))
    (loop for i below 32 collect (llvm-build-extract-value builder call i (format nil "tc_v~d" i)))))

(defun %208-stage-base-i32 (builder var-env stage spec)
  "Endeavour 208.  The staging buffer's shared address (i32), as %199-stage-base-i32 finds it, from the
   implicit scratch record named STAGE with canonical type SPEC."
  (let ((slot (gethash stage var-env)))
    (unless slot
      (error "store-tile-at :via :tma: missing implicit staging argument ~a" stage))
    (let* ((sty (ensure-struct-llvm-type (mangle-template-struct-name (first spec) (rest spec))))
           (v   (llvm-build-load2 builder sty slot "tc_stage_rec")))
      (loop repeat 4
            for kind = (crisp.llvm-bindings::llvm-get-type-kind (llvm-type-of v))
            do (cl:cond
                 ((= kind crisp.llvm-bindings::+llvm-pointer-type-kind+)
                  (return-from %208-stage-base-i32
                    (llvm-build-ptr-to-int builder v (llvm-int32-type) "tc_stage_addr")))
                 ((= kind crisp.llvm-bindings::+llvm-struct-type-kind+)
                  (setf v (llvm-build-extract-value builder v 0 "tc_stage_field")))
                 (t (cl:return))))
      (error "store-tile-at :via :tma: could not find the staging buffer's pointer in ~a" stage))))

(defun %208-gen-tma-store (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208.  (store-tile-at (to-bfloat16 D) C (ROW COL) :via :tma) from tensor memory.  Each warp
   owns 32 accumulator rows (lane quarter warp mod 4), each thread one row.  Per 64-column chunk:
     tcgen05.ld two x32 -> 64 f32 -> 32 packed 16-bit pairs;
     the thread writes its 128-byte row into its warp's 4 KB staging slice -- two 16 x 64 boxes of
       2 KB, SWIZZLE_128B: 16-byte chunk j of box row r lives at chunk j ^ (r mod 8) -- as 8 x st.shared.v4;
     fence.proxy.async + bar.warp.sync; lane 0 issues the two box stores (rows +0 and +16), commit.
   Before a slice is rewritten, lane 0 waits for its previous reads; once more at the end.  The slice is
   warp mod (staging slices), so a warpgroup that is not at warp 0 still gets four distinct slices."
  (flet ((gen (n) (extract-primary-value builder
                                         (generate-node-ir n builder module var-env di-builder di-scope location-map)
                                         (semantic-node-type n))))
    (destructuring-bind (d-node row-node col-node) (semantic-tcgen05-op-args node)
      (let* ((pl     (semantic-tcgen05-op-plist node))
             (i32    (llvm-int32-type))
             (i64    (llvm-int64-type))
             (n      (getf pl :n))
             (bf16-p (string= (symbol-name (getf pl :element)) "BFLOAT16"))
             (h16    (if bf16-p (crisp.llvm-bindings::llvm-bfloat-type) (crisp.llvm-bindings::llvm-half-type)))
             (v2f    (llvm-vector-type (llvm-float-type) 2))
             (v2h    (llvm-vector-type h16 2))
             (d-val  (gen d-node))
             (row0   (gen row-node))
             (col0   (gen col-node))
             (desc   (%tma-lookup-descriptor-ptr builder var-env (getf pl :dest-sym)
                                                 (llvm-pointer-type (llvm-int8-type) 1))))
        (unless desc
          (error "store-tile-at :via :tma: no CUtensorMap descriptor for ~a in var-env" (getf pl :dest-sym)))
        (flet ((k (v) (llvm-const-int i32 v nil))
               (asm (types args text cons) (%build-inline-asm-call builder (llvm-void-type) types args text cons)))
          (let* ((tmap  (llvm-build-ptr-to-int
                         builder (llvm-build-addrspace-cast builder desc (llvm-pointer-type (llvm-int8-type) 0) "tc_map")
                         i64 "tc_map_i64"))
                 (tid   (%208-linear-tid builder module))
                 (lane  (crisp.llvm-bindings::llvm-build-and builder tid (k 31) "tc_lane"))
                 (warp  (crisp.llvm-bindings::llvm-build-l-shr builder tid (k 5) "tc_warp"))
                 (wq    (crisp.llvm-bindings::llvm-build-and builder warp (k 3) "tc_wq"))
                 (slice (crisp.llvm-bindings::llvm-build-urem builder warp (k (getf pl :slices)) "tc_slice"))
                 (stage (%208-stage-base-i32 builder var-env (getf pl :stage) (getf pl :stage-spec)))
                 (align (crisp.llvm-bindings::llvm-build-and builder (llvm-build-add builder stage (k 1023) "tc_pad")
                                                             (k #xFFFFFC00) "tc_1k"))
                 (base  (llvm-build-add builder align (llvm-build-mul builder slice (k *199-stage-bytes-per-warp*) "tc_soff")
                                        "tc_slice_base"))
                 (y0    (llvm-build-add builder row0 (crisp.llvm-bindings::llvm-build-shl builder wq (k 5) "tc_wq32") "tc_y"))
                 (box   (crisp.llvm-bindings::llvm-build-l-shr builder lane (k 4) "tc_box"))
                 (rr    (crisp.llvm-bindings::llvm-build-and builder lane (k 15) "tc_rr"))
                 (sw    (crisp.llvm-bindings::llvm-build-and builder rr (k 7) "tc_sw"))
                 (rowb  (llvm-build-add builder base
                                        (llvm-build-add builder (crisp.llvm-bindings::llvm-build-shl builder box (k 11) "tc_box2k")
                                                        (crisp.llvm-bindings::llvm-build-shl builder rr (k 7) "tc_rr128") "tc_rowoff")
                                        "tc_row_base"))
                 (tbase (llvm-build-add builder
                                        (llvm-build-add builder (llvm-build-load2 builder i32 (%208-tmem-slot module) "tmem_base")
                                                        (llvm-build-extract-value builder d-val 0 "tc_col") "tc_t0")
                                        (crisp.llvm-bindings::llvm-build-shl builder wq (k 21) "tc_lane_bits") "tc_tbase")))
            (%208-asm builder "tcgen05.fence::after_thread_sync;")
            (dotimes (c (floor n 64))
              (when (plusp c)
                (asm (list i32) (list lane)
                     "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.wait_group.read 0; }" "r")
                (asm nil nil "bar.warp.sync -1;" ""))
              (let* ((vals (append (%208-tmem-ld32 builder module (llvm-build-add builder tbase (k (* 64 c)) "tc_ta"))
                                   (%208-tmem-ld32 builder module (llvm-build-add builder tbase (k (+ (* 64 c) 32)) "tc_tb"))))
                     (packed (loop for (lo hi) on vals by #'cddr
                                   collect (let* ((v (llvm-build-insert-element
                                                      builder (llvm-get-undef v2f)
                                                      (llvm-build-bit-cast builder lo (llvm-float-type) "tc_lo") (k 0) "tc_p0"))
                                                  (v (llvm-build-insert-element
                                                      builder v (llvm-build-bit-cast builder hi (llvm-float-type) "tc_hi") (k 1) "tc_p1")))
                                             (llvm-build-bit-cast builder (llvm-build-fp-trunc builder v v2h "tc_cvt") i32 "tc_b32")))))
                (dotimes (j 8)
                  (let ((addr (llvm-build-add builder rowb
                                              (crisp.llvm-bindings::llvm-build-shl
                                               builder (crisp.llvm-bindings::llvm-build-xor builder (k j) sw "tc_jx") (k 4) "tc_j16")
                                              "tc_st")))
                    (asm (list i32 i32 i32 i32 i32)
                         (list addr (nth (* 4 j) packed) (nth (+ (* 4 j) 1) packed)
                               (nth (+ (* 4 j) 2) packed) (nth (+ (* 4 j) 3) packed))
                         "st.shared.v4.b32 [$0], {$1, $2, $3, $4};" "r,r,r,r,r"))))
              (asm nil nil "fence.proxy.async.shared::cta;" "")
              (asm nil nil "bar.warp.sync -1;" "")
              (dotimes (b 2)
                (asm (list i32 i64 i32 i32 i32)
                     (list lane tmap
                           (llvm-build-add builder col0 (k (* 64 c)) "tc_x")
                           (if (zerop b) y0 (llvm-build-add builder y0 (k 16) "tc_y16"))
                           (if (zerop b) base (llvm-build-add builder base (k 2048) "tc_src")))
                     "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.tensor.2d.global.shared::cta.bulk_group [$1, {$2, $3}], [$4]; }"
                     "r,l,r,r,r"))
              (asm (list i32) (list lane)
                   "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.commit_group; }" "r"))
            (asm (list i32) (list lane)
                 "{ .reg .pred p; setp.eq.u32 p, $0, 0; @p cp.async.bulk.wait_group.read 0; }" "r")
            (asm nil nil "bar.warp.sync -1;" "")
            (%208-asm builder "tcgen05.fence::before_thread_sync;")
            (log:debug "208 codegen :via :tma: N=~a chunks=~a ~a slices=~a" n (floor n 64) (if bf16-p "bf16" "f16") (getf pl :slices))
            (values (llvm-const-int i64 0 nil) nil)))))))

(defun %208-idesc (m n elem b-elem)
  "Endeavour 208.  The 32-bit instruction descriptor (CUTLASS UMMA::InstrDescriptor):
   c_format at [4,6) (F32 = 1, S32 = 2); a_format / b_format at [7,10) / [10,13) (F16 0, BF16 1,
   TF32 2; UINT8 0, INT8 1); A and B K-major (bits 15, 16 = 0); N >> 3 at [17,23); M >> 4 at
   [24,29).  Saturate (bit 3) stays 0: an s32 accumulator wraps, as mma.sync's does."
  (let ((af (nth-value 2 (%208-mma-kind elem)))
        (bf (nth-value 2 (%208-mma-kind b-elem)))
        (cf (if (%int-operand-p elem) 2 1)))
    (logior (ash cf 4) (ash af 7) (ash bf 10) (ash (ash n -3) 17) (ash (ash m -4) 24))))

(defun %208-gen-ld (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208.  tcgen05.ld.sync.aligned.32x32b.x32 + wait::ld: the thread's own lane (32(warp mod 4)
   + lane) and the 32 columns of chunk C.  Phase 3: an s32 row (plist :int) keeps the cells as i32;
   an f32 row bitcasts them.  Address = base + COLUMN + 32C + (lane << 16); the lane's
   32(warp mod 4) part is (warp mod 4) << 21.  Returns the TCGEN05-ROW32-F32 record."
  (let* ((d-node (first (semantic-tcgen05-op-args node)))
         (chunk  (getf (semantic-tcgen05-op-plist node) :chunk))
         (i32    (llvm-int32-type))
         (d-val  (extract-primary-value builder
                                        (generate-node-ir d-node builder module var-env di-builder di-scope location-map)
                                        (semantic-node-type d-node)))
         (col    (llvm-build-extract-value builder d-val 0 "tc_col"))
         (tid    (%208-linear-tid builder module))
         (w4     (crisp.llvm-bindings::llvm-build-and
                  builder (crisp.llvm-bindings::llvm-build-l-shr builder tid (llvm-const-int i32 5 nil) "tc_warp")
                  (llvm-const-int i32 3 nil) "tc_wq"))
         (lane   (crisp.llvm-bindings::llvm-build-shl builder w4 (llvm-const-int i32 21 nil) "tc_lane_bits"))
         (base   (llvm-build-load2 builder i32 (%208-tmem-slot module) "tmem_base"))
         (addr   (llvm-build-add builder
                                 (llvm-build-add builder (llvm-build-add builder base col "tc_a0") lane "tc_a1")
                                 (llvm-const-int i32 (* 32 chunk) nil) "tc_taddr"))
         (asm    (format nil "tcgen05.ld.sync.aligned.32x32b.x32.b32 {~{$~d~^, ~}}, [$32];~%	tcgen05.wait::ld.sync.aligned;"
                         (loop for i below 32 collect i)))
         (cons   (format nil "~{~a~^,~},r,~~{memory}" (loop repeat 32 collect "=r")))
         (call   (%build-inline-asm-call builder (%wgmma-struct-of-regs module i32 32) (list i32) (list addr) asm cons))
         (row-type (semantic-tcgen05-op-type node))
         (agg    (llvm-get-undef (crisp-type-to-llvm-type row-type module))))
    (dotimes (i 32)
      (setf agg (llvm-build-insert-value
                 builder agg
                 (let ((cell (llvm-build-extract-value builder call i (format nil "tc_r~d" i))))
                   (if (getf (semantic-tcgen05-op-plist node) :int)
                       cell
                       (llvm-build-bit-cast builder cell (llvm-float-type) (format nil "tc_f~d" i))))
                 i (format nil "tc_row~d" i))))
    (values agg nil)))

(defun %208-gen-load-scales (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208 phase 4.  One elected thread (lane 0 inside a warp-spec role, else thread 0 -- the
   TMA load's own rule, so it is the same thread and in program order before the codes load's
   arrive.expect_tx): mbarrier.expect_tx for every scale byte, then one cp.async.bulk per row block,
   completing on the barrier.  No arrival: the barrier's count is the codes loads', as before."
  (flet ((gen (n) (generate-node-ir n builder module var-env di-builder di-scope location-map)))
    (destructuring-bind (s-ref sf-ref kext-node c0-node c1-node bar-node) (semantic-tcgen05-op-args node)
      (let* ((pl     (semantic-tcgen05-op-plist node))
             (i32    (llvm-int32-type))
             (i64    (llvm-int64-type))
             (aps    (getf pl :aps))
             (nb     (getf pl :row-blocks))
             (s-ptr  (nth-value 2 (gen s-ref)))
             (sf-ptr (nth-value 2 (gen sf-ref)))
             (kext   (gen kext-node))
             (c0     (gen c0-node))
             (c1     (gen c1-node))
             (mbar   (%208-barrier-addr builder (gen bar-node)))
             (katoms (crisp.llvm-bindings::llvm-build-udiv builder kext (llvm-const-int i64 (* 4 (getf pl :vec)) nil) "sf_katoms"))
             (leader (if (getf pl :ws-leader)
                         (llvm-build-icmp builder +llvm-int-eq+ (%ptx-read-warp-sreg builder module "laneid")
                                          (llvm-const-int i32 0 nil) "sf_lane0")
                         (llvm-build-icmp builder +llvm-int-eq+ (%208-linear-tid builder module)
                                          (llvm-const-int i32 0 nil) "sf_tid0"))))
        (unless (and s-ptr sf-ptr)
          (error "208 %208-load-scales: no pointer for the scales (~a) or the scales tile (~a)" s-ptr sf-ptr))
        (log:debug "208 gen load-scales: ~a row block~:p x ~a atom~:p" nb aps)
        (%208-if builder leader
                 (lambda ()
                   (let ((s-addr  (llvm-build-ptr-to-int builder s-ptr i64 "sf_src0"))
                         (sf-addr (llvm-build-ptr-to-int builder sf-ptr i32 "sf_dst0")))
                     (%208-asm builder "mbarrier.expect_tx.relaxed.cta.shared::cta.b64 [$0], $1;"
                               "r,r,~{memory}" nil (list i32 i32)
                               (list mbar (llvm-const-int i32 (* nb aps 512) nil)))
                     (dotimes (j nb)
                       (let* ((rb   (llvm-build-add builder (llvm-build-mul builder c0 (llvm-const-int i64 nb nil) "sf_rb0")
                                                    (llvm-const-int i64 j nil) "sf_rb"))
                              (atom (llvm-build-add builder (llvm-build-mul builder rb katoms "sf_rowatoms")
                                                    (llvm-build-mul builder c1 (llvm-const-int i64 aps nil) "sf_katom")
                                                    "sf_atom"))
                              (src  (llvm-build-add builder s-addr
                                                    (llvm-build-mul builder atom (llvm-const-int i64 512 nil) "sf_off")
                                                    "sf_src"))
                              (dst  (llvm-build-add builder sf-addr (llvm-const-int i32 (* j aps 512) nil) "sf_dst")))
                         (%208-asm builder
                                   "cp.async.bulk.shared::cluster.global.mbarrier::complete_tx::bytes [$0], [$1], $2, [$3];"
                                   "r,l,r,r,~{memory}" nil (list i32 i64 i32 i32)
                                   (list dst src (llvm-const-int i32 (* aps 512) nil) mbar))))))
                 "sf_issue")
        (values (llvm-const-int i64 0 nil) nil)))))

(defun %208-cp-desc (builder base-ptr byte-off)
  "Endeavour 208 phase 4.  The tcgen05.cp source descriptor of one 512-byte scale atom: K-major,
   no swizzle (layout 0), start >> 4 at [0,14), LBO 0 (one core matrix along K), SBO 128 B (enc 8:
   8-row x 16-byte core matrices) at [32,46), version 1 at bit 46.  See isa-notes.md, Phase 4."
  (let* ((i32 (llvm-int32-type)) (i64 (llvm-int64-type))
         (addr0 (llvm-build-ptr-to-int builder base-ptr i32 "sf_addr"))
         (addr  (if (zerop byte-off) addr0 (llvm-build-add builder addr0 (llvm-const-int i32 byte-off nil) "sf_addr_a")))
         (msk   (crisp.llvm-bindings::llvm-build-and
                 builder (crisp.llvm-bindings::llvm-build-l-shr builder addr (llvm-const-int i32 4 nil) "sf_sh")
                 (llvm-const-int i32 #x3FFF nil) "sf_start")))
    (crisp.llvm-bindings::llvm-build-or builder (llvm-build-zext builder msk i64 "sf_start64")
                                        (llvm-const-int i64 (logior (ash 8 32) (ash 1 46)) nil) "sf_desc")))

(defun %208-idesc-bs (m n info a-sf-id b-sf-id)
  "Endeavour 208 phase 4.  The block-scaled instruction descriptor (CUTLASS InstrDescriptorBlockScaled):
   b_sf_id [4,6), a_format [7,10), b_format [10,13), K-major (15, 16 = 0), N >> 3 [17,23),
   scale_format bit 23 (UE4M3 0, UE8M0 1), M >> 4 [24,29), a_sf_id [29,31).  No c_format: D is f32."
  (let ((f (getf info :fmt)))
    (logior (ash b-sf-id 4) (ash f 7) (ash f 10) (ash (ash n -3) 17) (ash (getf info :sfmt) 23)
            (ash (ash m -4) 24) (ash a-sf-id 29))))

(defun %208-emit-sync-wait (builder site mbar-addr)
  "Endeavour 208.  A synchronous site's wait: every executing thread waits for the site mbarrier's next
   phase (parity from an entry-block visit counter), then fence::after_thread_sync.  Possible cleanup: %208-gen-mma
   has the same code inline; it should call this."
  (let* ((i32    (llvm-int32-type))
         (ctr    (%208-entry-counter builder (format nil "tc_sync_ctr_~d" site)))
         (visit  (llvm-build-load2 builder i32 ctr "tc_visit"))
         (parity (crisp.llvm-bindings::llvm-build-and builder visit (llvm-const-int i32 1 nil) "tc_parity"))
         (fn     (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
         (wait-bb (llvm-append-basic-block fn "tc_wait"))
         (done-bb (llvm-append-basic-block fn "tc_wait_done")))
    (llvm-build-br builder wait-bb)
    (llvm-position-builder-at-end builder wait-bb)
    (let ((ok (%gen-nvvm-mbarrier-try-wait-parity builder mbar-addr parity)))
      (llvm-build-cond-br builder (llvm-build-icmp builder +llvm-int-ne+ ok (llvm-const-int i32 0 nil) "tc_done")
                          done-bb wait-bb))
    (llvm-position-builder-at-end builder done-bb)
    (llvm-build-store builder (llvm-build-add builder visit (llvm-const-int i32 1 nil) "tc_visit_next") ctr)
    (%208-asm builder "tcgen05.fence::after_thread_sync;")))

(defun %208-gen-mma-bs (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208 phase 4.  The block-scaled D += (A*sA).(B*sB).  Lane 0 of the issuing warp:
     1. tcgen05.cp.32x128b.warpx4 each scale atom into the site's scale columns -- A's atom a at
        SF + 4a; B's row block j, atom a at SF + 4*aps + 4*(a*nb + j) (column n div 32 within a K atom);
     2. four tcgen05.mma.kind::<block kind>, instruction kk reading scale atom (kk*spi) div 4 at
        byte / half-word SF_ID (kk*spi) mod 4 -- a per-instruction instruction descriptor;
     3. commit, to :on-complete's barrier or to the site's own mbarrier (then every thread waits).
   The copies and MMAs come from one thread, so the tensor pipe keeps them in order (as CUTLASS)."
  (flet ((gen (n) (generate-node-ir n builder module var-env di-builder di-scope location-map)))
    (destructuring-bind (d-node a-node b-node sfa-node sfb-node &optional bar-node) (semantic-tcgen05-op-args node)
      (let* ((pl     (semantic-tcgen05-op-plist node))
             (info   (getf pl :block))
             (i32    (llvm-int32-type))
             (i64    (llvm-int64-type))
             (m (getf pl :m)) (n (getf pl :n))
             (aps    (getf pl :aps))
             (nb     (getf pl :row-blocks-b))
             (spi    (getf info :spi))
             (d-val  (extract-primary-value builder (gen d-node) (semantic-node-type d-node)))
             (col    (llvm-build-extract-value builder d-val 0 "tc_col"))
             (fresh  (llvm-build-extract-value builder d-val 1 "tc_fresh"))
             (a-ptr  (nth-value 2 (gen a-node)))
             (b-ptr  (nth-value 2 (gen b-node)))
             (sfa-ptr (nth-value 2 (gen sfa-node)))
             (sfb-ptr (nth-value 2 (gen sfb-node)))
             (bar-addr (and bar-node (%208-barrier-addr builder (gen bar-node))))
             (site   (getf pl :sync-site))
             (mbar-addr (and site
                             (let* ((kinfo (%208-kernel-tc-info (getf pl :kernel)))
                                    (g (%208-sync-mbar-global module (getf pl :kernel) (getf kinfo :sync-sites 1))))
                               (llvm-build-ptr-to-int builder (%gen-nvvm-mbar-slot-ptr builder g site) i32 "tc_sync_mbar"))))
             (tid    (%208-linear-tid builder module))
             (issuer (llvm-build-icmp builder +llvm-int-eq+ tid
                                      (llvm-const-int i32 (* 32 (getf pl :issue-warp)) nil) "tc_issuer")))
        (unless (and a-ptr b-ptr sfa-ptr sfb-ptr)
          (error "208 block-scaled MMA: an operand did not yield a shared-memory pointer (a ~a b ~a sfa ~a sfb ~a)"
                 a-ptr b-ptr sfa-ptr sfb-ptr))
        (log:debug "208 gen mma-bs ~a ~ax~a aps ~a nb ~a sf-col ~a" (getf info :kind) m n aps nb (getf pl :sf-col))
        (%208-if builder issuer
                 (lambda ()
                   (let* ((base (llvm-build-load2 builder i32 (%208-tmem-slot module) "tmem_base"))
                          (dt   (llvm-build-add builder base col "tc_d"))
                          (sfa  (llvm-build-add builder base (llvm-const-int i32 (getf pl :sf-col) nil) "tc_sfa"))
                          (sfb  (llvm-build-add builder sfa (llvm-const-int i32 (* 4 aps) nil) "tc_sfb"))
                          (en0  (llvm-build-zext builder
                                                 (llvm-build-icmp builder +llvm-int-eq+ fresh (llvm-const-int i32 0 nil) "tc_acc")
                                                 i32 "tc_en0")))
                     (%208-asm builder "tcgen05.fence::after_thread_sync;")
                     (flet ((cp (taddr src-ptr off)
                              (%208-asm builder "tcgen05.cp.cta_group::1.32x128b.warpx4 [$0], $1;"
                                        "r,l,~{memory}" nil (list i32 i64)
                                        (list taddr (%208-cp-desc builder src-ptr off)))))
                       (dotimes (a aps)
                         (cp (llvm-build-add builder sfa (llvm-const-int i32 (* 4 a) nil) "tc_sfa_a") sfa-ptr (* a 512)))
                       (dotimes (j nb)
                         (dotimes (a aps)
                           (cp (llvm-build-add builder sfb (llvm-const-int i32 (* 4 (+ (* a nb) j)) nil) "tc_sfb_a")
                               sfb-ptr (* (+ (* j aps) a) 512)))))
                     (dotimes (kk 4)
                       (let* ((s   (* kk spi))
                              (atm (floor s 4))
                              (id  (mod s 4)))
                         (%208-asm builder
                                   (format nil "{ .reg .pred p; setp.ne.b32 p, $4, 0; tcgen05.mma.cta_group::1.kind::~a [$0], $1, $2, $3, [$5], [$6], p; }"
                                           (getf info :kind))
                                   "r,l,l,r,r,r,r,~{memory}" nil (list i32 i64 i64 i32 i32 i32 i32)
                                   (list dt
                                         (%208-smem-desc builder a-ptr (* kk 32))
                                         (%208-smem-desc builder b-ptr (* kk 32))
                                         (llvm-const-int i32 (%208-idesc-bs m n info id id) nil)
                                         (if (zerop kk) en0 (llvm-const-int i32 1 nil))
                                         (llvm-build-add builder sfa (llvm-const-int i32 (* 4 atm) nil) "tc_sfa_k")
                                         (llvm-build-add builder sfb (llvm-const-int i32 (* 4 atm nb) nil) "tc_sfb_k")))))
                     (%208-commit-asm builder (or bar-addr mbar-addr))))
                 "tc_issue")
        (when site
          (%208-emit-sync-wait builder site mbar-addr))
        (values (llvm-build-insert-value builder d-val (llvm-const-int i32 0 nil) 1 "tc_d_used") nil)))))

(defmethod generate-node-ir ((node semantic-tcgen05-op) builder module var-env di-builder di-scope location-map)
  "Endeavour 208.  Dispatch on the tcgen05 operation.  Phase 4 adds :load-scales."
  (let ((void (lambda () (values (llvm-const-int (llvm-int64-type) 0 nil) nil))))
    (ecase (semantic-tcgen05-op-op node)
      (:mma (%208-gen-mma node builder module var-env di-builder di-scope location-map))
      (:ld  (%208-gen-ld node builder module var-env di-builder di-scope location-map))
      (:tma-store (%208-gen-tma-store node builder module var-env di-builder di-scope location-map))
      (:load-scales (%208-gen-load-scales node builder module var-env di-builder di-scope location-map))
      (:commit
       (let* ((bar-addr (%208-barrier-addr builder (generate-node-ir (first (semantic-tcgen05-op-args node))
                                                                    builder module var-env di-builder di-scope location-map)))
              (i32 (llvm-int32-type))
              (tid (%208-linear-tid builder module)))
         (%208-if builder (llvm-build-icmp builder +llvm-int-eq+ tid
                                           (llvm-const-int i32 (* 32 (getf (semantic-tcgen05-op-plist node) :issue-warp)) nil)
                                           "tc_committer")
                  (lambda () (%208-commit-asm builder bar-addr))
                  "tc_commit")
         (funcall void)))
      (:fence-after  (%208-asm builder "tcgen05.fence::after_thread_sync;")  (funcall void))
      (:fence-before (%208-asm builder "tcgen05.fence::before_thread_sync;") (funcall void)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 213 -- the MN-major tcgen05 shared-memory descriptor (:b-major :mn)
;;;; See tests/spec/213-tcgen05-transb/tcgen05-transb.md.
;;;; ----------------------------------------------------------------------

(defun %213-smem-desc-mn (builder base-ptr kslice-byte-off lbo-bytes)
  "Endeavour 213.  The Blackwell shared-memory descriptor of an MN-MAJOR 16-bit operand under the 128-byte
   swizzle: 198's MN-major layout (CUTLASS Major::MN, B128 -- 64 MN elements per 128-byte row, 8 rows per
   1024-byte atom; LBO = the stride between 64-wide MN atoms = one TMA box, LBO-BYTES; SBO = the stride
   between 8-row K groups = 1024) with %208-smem-desc's Blackwell fields: VERSION 1 at [46,48) and
   SWIZZLE_128B = 2 at [61,64).  The k16 slice advances KSLICE-BYTE-OFF = 16 rows x 128 B per slice."
  (let* ((i32 (llvm-int32-type)) (i64 (llvm-int64-type))
         (const-val (logior (ash (floor lbo-bytes 16) 16) (ash (floor 1024 16) 32) (ash 1 46) (ash 2 61)))
         (addr0 (llvm-build-ptr-to-int builder base-ptr i32 "tcmn_addr"))
         (addr  (if (zerop kslice-byte-off) addr0
                    (llvm-build-add builder addr0 (llvm-const-int i32 kslice-byte-off nil) "tcmn_addr_k")))
         (sh    (crisp.llvm-bindings::llvm-build-l-shr builder addr (llvm-const-int i32 4 nil) "tcmn_sh"))
         (msk   (crisp.llvm-bindings::llvm-build-and builder sh (llvm-const-int i32 #x3FFF nil) "tcmn_start"))
         (st64  (llvm-build-zext builder msk i64 "tcmn_start64")))
    (log:debug "213 MN-major B descriptor: LBO=~a SBO=1024 kslice-off=~a" lbo-bytes kslice-byte-off)
    (crisp.llvm-bindings::llvm-build-or builder st64 (llvm-const-int i64 const-val nil) "tcmn_desc")))

(defun %208-gen-mma-plain (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208.  The 16-bit / tf32 / int8 emitter (was %208-gen-mma).  D += A.B: lane 0 of the issuing warp builds the descriptors and issues K/16
   tcgen05.mma.kind::f16 (the first with enable-input-d = !FRESH, the rest accumulating), then commits
   -- to :on-complete's barrier, or to this site's own mbarrier, on which every executing thread then
   waits (parity from an entry-block visit counter) before fence::after_thread_sync.  Returns D with
   FRESH cleared.
   Endeavour 213: a :b-mn node sets the instruction descriptor's transpose-B bit (16) and reads B through
   %213-smem-desc-mn (LBO = one 64-wide TMA box of K rows, SBO 1024; the k16 slice advances 2048 bytes)."
  (flet ((gen (n) (generate-node-ir n builder module var-env di-builder di-scope location-map)))
    (destructuring-bind (d-node a-node b-node &optional bar-node) (semantic-tcgen05-op-args node)
      (let* ((pl     (semantic-tcgen05-op-plist node))
             (i32    (llvm-int32-type))
             (i64    (llvm-int64-type))
             (d-val  (extract-primary-value builder (gen d-node) (semantic-node-type d-node)))
             (col    (llvm-build-extract-value builder d-val 0 "tc_col"))
             (fresh  (llvm-build-extract-value builder d-val 1 "tc_fresh"))
             (a-ptr  (nth-value 2 (gen a-node)))
             (b-ptr  (nth-value 2 (gen b-node)))
             (bar-addr (and bar-node (%208-barrier-addr builder (gen bar-node))))
             (site   (getf pl :sync-site))
             (mbar-addr (and site
                             (let* ((info (%208-kernel-tc-info (getf pl :kernel)))
                                    (g (%208-sync-mbar-global module (getf pl :kernel) (getf info :sync-sites 1))))
                               (llvm-build-ptr-to-int builder (%gen-nvvm-mbar-slot-ptr builder g site) i32 "tc_sync_mbar"))))
             (tid    (%208-linear-tid builder module))
             (issuer (llvm-build-icmp builder +llvm-int-eq+ tid
                                      (llvm-const-int i32 (* 32 (getf pl :issue-warp)) nil) "tc_issuer"))
             (b-mn   (getf pl :b-mn))
             (idesc  (logior (%208-idesc (getf pl :m) (getf pl :n) (getf pl :elem) (getf pl :b-elem))
                             (if b-mn (ash 1 16) 0)))
             (kind   (%208-mma-kind (getf pl :elem)))
             (slices (floor (getf pl :k) (nth-value 1 (%208-mma-kind (getf pl :elem))))))
        ;; As for wgmma: a tf32 MMA under a non-fast precision silently does not honour IEEE.
        (when (and (string= kind "tf32") (not (eq *math-precision* :fast)))
          (format *error-output*
                  "WARNING: tcgen05-accumulate-via-tile uses tf32 tensor cores, but math-precision is '~(~a~)' — the IEEE accuracy request is not honored (results are tf32). Use (with-precision (fast) ...), (declaim (precision fast)), or --math-precision=fast.~%"
                  *math-precision*))
        (unless (and a-ptr b-ptr)
          (error "tcgen05: A/B (~ tile 0 0) did not yield a shared-memory pointer (a ~a b ~a)" a-ptr b-ptr))
        (log:debug "208 gen mma: idesc #x~8,'0x slices ~a issue-warp ~a site ~a on-complete ~a b-mn ~a"
                   idesc slices (getf pl :issue-warp) site (and bar-node t) b-mn)
        (%208-if builder issuer
                 (lambda ()
                   (let* ((base (llvm-build-load2 builder i32 (%208-tmem-slot module) "tmem_base"))
                          (dt   (llvm-build-add builder base col "tc_d"))
                          (en0  (llvm-build-zext builder
                                                 (llvm-build-icmp builder +llvm-int-eq+ fresh (llvm-const-int i32 0 nil) "tc_acc")
                                                 i32 "tc_en0")))
                     (%208-asm builder "tcgen05.fence::after_thread_sync;")
                     (dotimes (kk slices)
                       (%208-asm builder
                                 (format nil "{ .reg .pred p; setp.ne.b32 p, $4, 0; tcgen05.mma.cta_group::1.kind::~a [$0], $1, $2, $3, p; }" kind)
                                 "r,l,l,r,r,~{memory}" nil (list i32 i64 i64 i32 i32)
                                 (list dt
                                       (%208-smem-desc builder a-ptr (* kk 32))
                                       (if b-mn
                                           (%213-smem-desc-mn builder b-ptr (* kk 2048) (* (getf pl :k) 128))
                                           (%208-smem-desc builder b-ptr (* kk 32)))
                                       (llvm-const-int i32 idesc nil)
                                       (if (zerop kk) en0 (llvm-const-int i32 1 nil)))))
                     (%208-commit-asm builder (or bar-addr mbar-addr))))
                 "tc_issue")
        (when site
          ;; Synchronous: every executing thread waits for this site's next phase.
          (let* ((ctr    (%208-entry-counter builder (format nil "tc_sync_ctr_~d" site)))
                 (visit  (llvm-build-load2 builder i32 ctr "tc_visit"))
                 (parity (crisp.llvm-bindings::llvm-build-and builder visit (llvm-const-int i32 1 nil) "tc_parity"))
                 (fn     (llvm-get-basic-block-parent (llvm-get-insert-block builder)))
                 (wait-bb (llvm-append-basic-block fn "tc_wait"))
                 (done-bb (llvm-append-basic-block fn "tc_wait_done")))
            (llvm-build-br builder wait-bb)
            (llvm-position-builder-at-end builder wait-bb)
            (let ((ok (%gen-nvvm-mbarrier-try-wait-parity builder mbar-addr parity)))
              (llvm-build-cond-br builder (llvm-build-icmp builder +llvm-int-ne+ ok (llvm-const-int i32 0 nil) "tc_done")
                                  done-bb wait-bb))
            (llvm-position-builder-at-end builder done-bb)
            (llvm-build-store builder (llvm-build-add builder visit (llvm-const-int i32 1 nil) "tc_visit_next") ctr)
            (%208-asm builder "tcgen05.fence::after_thread_sync;")))
        (values (llvm-build-insert-value builder d-val (llvm-const-int i32 0 nil) 1 "tc_d_used") nil)))))

(defun %208-gen-mma (node builder module var-env di-builder di-scope location-map)
  "Endeavour 208.  Phase 4: a block-scaled MMA node (plist :block) goes to %208-gen-mma-bs; every other
   one to %208-gen-mma-plain (by name).  Possible cleanup: one emitter with the two issue sequences."
  (if (getf (semantic-tcgen05-op-plist node) :block)
      (%208-gen-mma-bs node builder module var-env di-builder di-scope location-map)
      (%208-gen-mma-plain node builder module var-env di-builder di-scope location-map)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-crisp-type-by-name (name)
  "Endeavour 224: the *crisp-types* entry of type NAME -- by symbol, else by name (package-blind),
   else through its alias.  A one-element list, a call's return-type list such as (FLOAT) from an
   accessor call, is its element.  NIL when there is none."
  (when (and (consp name) (null (rest name))) (setf name (first name)))
  (or (gethash name *crisp-types*)
      (and (symbolp name)
           (block scan
             (maphash (lambda (k v)
                        (when (and (symbolp k) (string= (symbol-name k) (symbol-name name)))
                          (return-from scan v)))
                      *crisp-types*)
             nil))
      (let ((r (ignore-errors (resolve-type-alias name))))
        (and r (not (eq r name)) (symbolp r) (gethash r *crisp-types*)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defvar *225-const-table-names* (make-hash-table :test #'equal)
  "Endeavour 225: (module-address . constant-addresses) -> the table's name, so a table's name is
   computed once per module.  LLVM uniques constants within a context, so the addresses identify the
   content inside one compile; the NAME comes from the printed values (%225-const-table-name).")

(defmethod %hw-lower ((op (eql '%225-bit-reverse)) builder module arg-vals arg-types result-type)
  "op-bit-reverse (endeavour 225): llvm.bitreverse.iN.  Behind the same helper as popcount
   (%185-helper-call): noinline on SPIR-V, where inline integer bodies gave the BMG wrong lanes
   (BUG 120 family); inlined on PTX."
  (declare (ignore result-type))
  (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
    (let ((ity (%hw-int-llvm-type bits lanes))
          (iname (format nil "llvm.bitreverse.~a" (%hw-intrinsic-suffix cat bits lanes nil))))
      (log:debug "225: lowering op-bit-reverse to ~a" iname)
      (%185-helper-call builder module (format nil "__crisp_bitreverse_~(~a~)" (first arg-types)) ity arg-vals
                        (lambda (b params) (%hw-call b module iname ity params "bitreverse"))))))

(defun %mark-function-convergent (fn module)
  "Adds the `convergent` function attribute to FN (a function of MODULE) and returns FN.
   BUG 210: a call to a convergent function may not be made control-dependent on more values
   by the optimizer, so a barrier or other collective can't be duplicated onto divergent
   paths.  Adding it twice is harmless."
  (llvm-add-attribute-at-index
   fn +llvm-attribute-function-index+
   (crisp.llvm-bindings::llvm-create-enum-attribute
    (llvm-get-module-context module)
    (crisp.llvm-bindings::llvm-get-enum-attribute-kind-for-name "convergent" 10)
    0))
  fn)

(defun %225-fnv1a-64 (string)
  "Endeavour 225: the 64-bit FNV-1a hash of STRING's character codes -- deterministic across processes
   and Lisp images, and over the WHOLE string (sxhash of a list only looks at a prefix)."
  (let ((h #xcbf29ce484222325))
    (loop for ch across string
          do (setf h (ldb (byte 64 0) (* (logxor h (char-code ch)) #x100000001b3))))
    h))

(defun %225-const-table-name (consts)
  "Endeavour 225: the global name of the constant table holding the LLVM constants CONSTS:
   __crisp_const_table_<n>_<FNV-1a of the printed constants>.  Was a hash of the constants' ADDRESSES
   (different in every compile, and sxhash only saw a prefix of the list).  Cached per module."
  (let* ((key (cons (and *compiler-session* (compiler-session-module *compiler-session*)
                         (cffi:pointer-address (compiler-session-module *compiler-session*)))
                    (mapcar #'cffi:pointer-address consts))))
    (or (gethash key *225-const-table-names*)
        (setf (gethash key *225-const-table-names*)
              (let ((text (with-output-to-string (o)
                            (dolist (c consts)
                              (write-string (crisp.llvm-bindings:llvm-print-value-to-string c) o)
                              (write-char #\, o)))))
                (format nil "__crisp_const_table_~d_~16,'0x" (length consts) (%225-fnv1a-64 text)))))))

(defmethod %hw-lower ((op (eql '%225-const-table-ref)) builder module arg-vals arg-types result-type)
  "Endeavour 225: a load of element ARG-VALS[0] (a ulong) from an internal, constant, initialized global
   [N x T] holding the constants ARG-VALS[1..] -- in address space 1 on PTX (global, read through the
   cache: lanes read different entries, which .const would serialize) and 2 on SPIR-V (UniformConstant).  Read-only, broadcast-friendly, and needs no
   kernel argument: the table travels with the module.
   ONE global per table per module: the table is found by name in MODULE before it is made.  A
   table's name is derived from its constants' VALUES (%225-const-table-name), so it is the same in
   every compile and two different tables never share a global."
  (declare (ignore arg-types result-type))
  (let* ((idx (first arg-vals))
         (consts (rest arg-vals))
         (n (length consts))
         (elem (llvm-type-of (first consts)))
         (arr-ty (crisp.llvm-bindings:llvm-array-type elem n))
         ;; PTX: GLOBAL memory (1), not .const (4).  The constant cache serializes when a warp's lanes read
         ;; different addresses -- every butterfly does -- which made fft! 3-19x slower than cuFFT on the
         ;; H100 (225 step 5).  SPIR-V keeps UniformConstant (2): the BMG matched oneMKL with it.
         (as (if (eq *target-backend* :ptx) 1 2))
         (name (%225-const-table-name consts))
         (existing (crisp.llvm-bindings:llvm-get-named-global module name))
         (g (if (and existing (not (cffi:null-pointer-p existing)))
                existing
                (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace module arr-ty name as)))
                  (cffi:with-foreign-object (vals :pointer n)
                    (loop for c in consts for k from 0 do (setf (cffi:mem-aref vals :pointer k) c))
                    (crisp.llvm-bindings:llvm-set-initializer
                     g (crisp.llvm-bindings::llvm-const-array2 elem vals n)))
                  (crisp.llvm-bindings::llvm-set-global-constant g 1)
                  (crisp.llvm-bindings:llvm-set-linkage g 8)              ; internal
                  (crisp.llvm-bindings::llvm-set-alignment g 16)
                  (log:debug "225: made constant table ~a: [~d x T] in addrspace ~d" name n as)
                  g))))
    (cffi:with-foreign-object (ix :pointer 2)
      (setf (cffi:mem-aref ix :pointer 0) (llvm-const-int (llvm-int64-type) 0 nil)
            (cffi:mem-aref ix :pointer 1) idx)
      (let ((ptr (crisp.llvm-bindings:llvm-build-in-bounds-gep2 builder arr-ty g ix 2 "ctab_ptr")))
        (crisp.llvm-bindings:llvm-build-load2 builder elem ptr "ctab_val")))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 226 -- working FNO (folded from the overlay, 2026-12-20)
;;;; See tests/spec/226-working-FNO/working-FNO.md.
;;;; ----------------------------------------------------------------------

(defparameter *226-shared-tensor-align* 16
  "Endeavour 226 step 4b: the byte alignment every launcher gives a LOCAL scratch tensor's offset in the
   dynamic shared window (hoist-cuda %cuda-shared-layout / %cuda-emit-local-scratch-tensor-arg, the C API's
   crisp_launch shared offsets), and which the PTX kernel entry therefore ASSUMES (%226-assume-offset-aligned).
   Known alignment lets LLVM merge a (complex float)'s two 32-bit halves into one 64-bit shared access:
   fft! 56.6 -> 44.6 us at N = 1024 on the H100.  NIL: assume nothing (the pre-226 code).")

(defun %226-assume-offset-aligned (builder module offset align)
  "Endeavour 226 step 4b: emit  llvm.assume((OFFSET & (ALIGN-1)) == 0)  for the i64 OFFSET.  The known low
   bits flow through the window base (declared 128-aligned) into every address made from it, so LLVM's
   alignment inference and load/store vectorizer can use them.  A launcher that broke the rule would get a
   misaligned-address fault from the vector access, never a silent re-addressing."
  (let* ((i64 (llvm-int64-type))
         (fn-ty (cffi:with-foreign-object (params :pointer 1)
                  (setf (cffi:mem-aref params :pointer 0) (crisp.llvm-bindings::llvm-int1-type))
                  (crisp.llvm-bindings::llvm-function-type (crisp.llvm-bindings::llvm-void-type) params 1 nil)))
         (existing (crisp.llvm-bindings::llvm-get-named-function module "llvm.assume"))
         (fn (if (and existing (not (cffi:null-pointer-p existing)))
                 existing
                 (crisp.llvm-bindings::llvm-add-function module "llvm.assume" fn-ty)))
         (low (crisp.llvm-bindings::llvm-build-and builder offset (llvm-const-int i64 (1- align) nil) "smem_off_low"))
         (ok (crisp.llvm-bindings::llvm-build-icmp builder crisp.llvm-bindings::+llvm-int-eq+ low
                                                    (llvm-const-int i64 0 nil) "smem_off_aligned")))
    (cffi:with-foreign-object (args :pointer 1)
      (setf (cffi:mem-aref args :pointer 0) ok)
      (crisp.llvm-bindings::llvm-build-call2 builder fn-ty fn args 1 ""))
    (log:debug "226: shared scratch tensor offset assumed ~d-aligned" align)
    offset))

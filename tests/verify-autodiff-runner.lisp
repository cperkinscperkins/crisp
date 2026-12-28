;;;; tests/verify-autodiff-runner.lisp
;;;;
;;;; On-metal AD verification runner.  Provides VERIFY-AUTODIFF, which takes
;;;; a forward + backward SPV pair and verifies that the analytical gradient
;;;; emitted by the backward kernel matches a central-difference numerical
;;;; gradient computed by running the forward kernel at x +/- h.
;;;;
;;;; Phase 1 scope (endeavor 103): scalar-cell-in / scalar-cell-out only.
;;;; Tensor/record/struct inputs come in later phases.
;;;;
;;;; Entry point:
;;;;
;;;;   (verify-autodiff fwd-spv-path bwd-spv-path fwd-kernel-name
;;;;                    &key bwd-kernel-name x seed-grad h atol verbose)
;;;;     => (values pass-p analytical numerical diff)
;;;;
;;;; This file loads OpenCL via CFFI at load time.  Loading it on a host
;;;; without an OpenCL ICD will signal at the (cffi:use-foreign-library)
;;;; step -- callers wanting to soft-skip should wrap LOAD in HANDLER-CASE.

(in-package :cl-user)

(unless (find-package :cffi)
  (format t "~&; Loading CFFI for verify-autodiff runner...~%")
  (ql:quickload :cffi :silent t))

;;; === Runtime selection ================================================
;;;
;;; *ad-runtime* picks which on-metal runtime VERIFY-AUTODIFF dispatches
;;; through:
;;;   :l0     -- Level Zero via ze_loader (default; SPV-correct on BMG).
;;;   :opencl -- OpenCL via the platform ICD (legacy; regressed on BMG
;;;              under recent Intel Graphics driver -- see bug 031).
;;;
;;; *ad-device* is the L0 device handle, set by runtime-init when L0 is
;;; the active runtime.  L0 helpers that need the device read it from
;;; this dynamic var so the per-helper dispatch signatures can stay
;;; identical to the OpenCL ones (which pass context + queue).

(defvar *ad-runtime* :l0
  "Which on-metal runtime VERIFY-AUTODIFF uses: :l0, :opencl or :cuda.

   Endeavor 147 added :cuda (CUDA Driver API, PTX modules).  The runtime is
   normally chosen per spec by the spec runner — see AD-SELECT-RUNTIME —
   rather than set by hand.")

(defvar *vad-input-elem-bytes* nil
  "Endeavour 163: alist of INPUT-NAME (string, case-insensitive) -> element BYTES, read from the
   forward kernel's .metacrisp :declared-signature by the spec runner before each verify.

   NIL, the default, means every input is 4-byte float — exactly the behaviour before 16-bit
   inputs existed, so a spec that never mentions half is bit-for-bit unaffected.

   It exists because a 16-BIT kernel's input buffer cannot be filled by the ordinary float
   writer: the runner sized every matrix input at 4 bytes/element and did no conversion, so A
   and B reached the device as fp32 bit patterns reinterpreted as half pairs and the kernel
   computed garbage.  Carried as a special rather than a new VERIFY-AUTODIFF keyword so the
   459-line VERIFY-AUTODIFF need not be rewritten to thread one more argument through.")

(defvar *vad-output-soa* nil
  "Endeavour 223: NIL, or -- while VERIFY-AUTODIFF runs a kernel whose output is a soa-vector --
   the plist from %VAD-OUTPUT-SOA-INFO (:n :plan :starts :footprint :grad-plan :grad-starts
   :grad-footprint).  A special, like *VAD-INPUT-ELEM-BYTES*, so %VAD-READ-Y / %VAD-ZERO-OUTPUT /
   %VAD-SEED-GRAD-OUTPUT and their ten call sites keep their signatures.")

(defvar *vad-output-double* nil
  "Endeavour 223: T while VERIFY-AUTODIFF runs a kernel whose VECTOR output holds doubles
   (directive output-elem=double).  A special for the same reason as *VAD-OUTPUT-SOA*.")

(defvar *ad-device* nil
  "L0 device handle (ze_device_handle_t) bound by runtime-init.  NIL when
   *AD-RUNTIME* is :opencl or when no runtime is initialised.")

(defvar *ad-context* nil
  "Active L0 context handle (ze_context_handle_t), bound by RUNTIME-INIT
   when *AD-RUNTIME* is :l0.  L0 helpers that need the context for
   transient command-queue/list creation read it from here.  NIL under
   :opencl.")

;;; === Per-runtime bindings =============================================
;;;
;;; Both bindings files are LOADED unconditionally -- the l0-* and cuda-*
;;; helpers below need their defcstructs / defcfuns present at compile
;;; time.  Neither file SIGNALS when its shared library is missing; each
;;; sets an availability flag instead (*l0-library-loaded* /
;;; *cuda-library-loaded*).  That is what lets this runner load on a
;;; CUDA-only pod or an Intel-only desktop and still serve whichever
;;; runtime the machine actually has.

(load (merge-pathnames "l0-bindings.lisp"
                       (make-pathname :defaults #.(or *compile-file-pathname*
                                                      *load-pathname*
                                                      *default-pathname-defaults*)
                                      :name nil :type nil)))

(load (merge-pathnames "cuda-bindings.lisp"
                       (make-pathname :defaults #.(or *compile-file-pathname*
                                                      *load-pathname*
                                                      *default-pathname-defaults*)
                                      :name nil :type nil)))

;;; === OpenCL Constants =================================================

(defconstant +CL-SUCCESS+ 0)
(defconstant +CL-DEVICE-TYPE-GPU+ 4)
(defconstant +CL-MEM-READ-WRITE+ 1)
(defconstant +CL-MEM-COPY-HOST-PTR+ 4)

;;; === OpenCL CFFI Bindings =============================================
;;;
;;; cl_ulong / cl_bitfield are unsigned long long (64-bit) per the OpenCL
;;; spec on all platforms.  CFFI :ulong is C unsigned long, which is 32-bit
;;; on Windows LLP64 -- so always use :uint64 for cl_ulong-typed args.

(cffi:define-foreign-library opencl
                             (:windows "OpenCL.dll")
                             (:unix "libOpenCL.so")
                             (t (:default "libOpenCL")))

(defvar *opencl-library-loaded* nil
  "T when an OpenCL ICD linked at load time.  Endeavor 147: tolerated
   rather than fatal, for the same reason as *L0-LIBRARY-LOADED* — this
   runner must load on machines that have only one of the three runtimes.")

(handler-case
    (progn (cffi:use-foreign-library opencl)
           (setf *opencl-library-loaded* t))
  (error (e)
    (setf *opencl-library-loaded* nil)
    (format t "~&; OpenCL ICD not available (~a) — :opencl runtime disabled.~%" e)))

(cffi:defcfun ("clGetPlatformIDs" cl-get-platform-ids) :int
              (num-entries :uint) (platforms :pointer) (num-platforms :pointer))

(cffi:defcfun ("clGetDeviceIDs" cl-get-device-ids) :int
              (platform :pointer) (device-type :uint64) (num-entries :uint)
              (devices :pointer) (num-devices :pointer))

(cffi:defcfun ("clCreateContext" cl-create-context) :pointer
              (properties :pointer) (num-devices :uint) (devices :pointer)
              (pfn-notify :pointer) (user-data :pointer) (errcode-ret :pointer))

(cffi:defcfun ("clCreateCommandQueue" cl-create-command-queue) :pointer
              (context :pointer) (device :pointer) (properties :uint64) (errcode-ret :pointer))

(cffi:defcfun ("clCreateProgramWithIL" cl-create-program-with-il) :pointer
              (context :pointer) (il :pointer) (length :size) (errcode-ret :pointer))

(cffi:defcfun ("clBuildProgram" cl-build-program) :int
              (program :pointer) (num-devices :uint) (device-list :pointer)
              (options :string) (pfn-notify :pointer) (user-data :pointer))

(cffi:defcfun ("clCreateKernel" cl-create-kernel) :pointer
              (program :pointer) (kernel-name :string) (errcode-ret :pointer))

(cffi:defcfun ("clCreateBuffer" cl-create-buffer) :pointer
              (context :pointer) (flags :uint64) (size :size)
              (host-ptr :pointer) (errcode-ret :pointer))

(cffi:defcfun ("clSetKernelArg" cl-set-kernel-arg) :int
              (kernel :pointer) (arg-index :uint) (arg-size :size) (arg-value :pointer))

(cffi:defcfun ("clEnqueueNDRangeKernel" cl-enqueue-ndrange-kernel) :int
              (command-queue :pointer) (kernel :pointer) (work-dim :uint)
              (global-work-offset :pointer) (global-work-size :pointer) (local-work-size :pointer)
              (num-events-in-wait-list :uint) (event-wait-list :pointer) (event :pointer))

(cffi:defcfun ("clEnqueueReadBuffer" cl-enqueue-read-buffer) :int
              (command-queue :pointer) (buffer :pointer) (blocking-read :uint)
              (offset :size) (size :size) (ptr :pointer)
              (num-events-in-wait-list :uint) (event-wait-list :pointer) (event :pointer))

(cffi:defcfun ("clEnqueueWriteBuffer" cl-enqueue-write-buffer) :int
              (command-queue :pointer) (buffer :pointer) (blocking-write :uint)
              (offset :size) (size :size) (ptr :pointer)
              (num-events-in-wait-list :uint) (event-wait-list :pointer) (event :pointer))

(cffi:defcfun ("clFinish" cl-finish) :int
              (command-queue :pointer))

(cffi:defcfun ("clReleaseMemObject" cl-release-mem-object) :int
              (memobj :pointer))

(cffi:defcfun ("clReleaseKernel" cl-release-kernel) :int
              (kernel :pointer))

(cffi:defcfun ("clReleaseProgram" cl-release-program) :int
              (program :pointer))

(cffi:defcfun ("clReleaseCommandQueue" cl-release-command-queue) :int
              (command-queue :pointer))

(cffi:defcfun ("clReleaseContext" cl-release-context) :int
              (context :pointer))

;;; === Helpers ===========================================================

(defmacro check-cl (form)
  `(let ((err ,form))
     (unless (= err +CL-SUCCESS+)
       (error "OpenCL error in ~a: ~a" ',form err))))

(defun read-spv-file (path)
  "Reads a SPIR-V binary file into a freshly-allocated (unsigned-byte 8) array."
  (with-open-file (stream path :direction :input :element-type '(unsigned-byte 8))
    (let* ((length (file-length stream))
           (data (make-array length :element-type '(unsigned-byte 8))))
      (read-sequence data stream)
      data)))

(defun opencl-create-program-and-kernel (context spv-data kernel-name)
  "Builds an OpenCL program from SPV-DATA and creates KERNEL-NAME.
   Returns (values program kernel)."
  (cffi:with-foreign-object (err :int)
    (cffi:with-foreign-object (il-ptr :uchar (length spv-data))
      (loop for i from 0 below (length spv-data)
            do (setf (cffi:mem-aref il-ptr :uchar i) (aref spv-data i)))
      (let* ((program (cl-create-program-with-il context il-ptr (length spv-data) err)))
        (check-cl (cffi:mem-ref err :int))
        (check-cl (cl-build-program program 0 (cffi:null-pointer) (cffi:null-pointer) (cffi:null-pointer) (cffi:null-pointer)))
        (let ((kernel (cl-create-kernel program kernel-name err)))
          (check-cl (cffi:mem-ref err :int))
          (values program kernel))))))

(defun opencl-create-float-cell-buffer (context)
  "Creates a 4-byte read/write cl_mem buffer for a single-float cell."
  (cffi:with-foreign-object (err :int)
    (let ((buffer (cl-create-buffer context +CL-MEM-READ-WRITE+ 4 (cffi:null-pointer) err)))
      (check-cl (cffi:mem-ref err :int))
      buffer)))

(defun opencl-write-float-cell (queue buffer value)
  "Writes VALUE (a single-float) to the 1-element float buffer."
  (cffi:with-foreign-object (data :float 1)
    (setf (cffi:mem-aref data :float 0) value)
    (check-cl (cl-enqueue-write-buffer queue buffer 1 0 4 data 0 (cffi:null-pointer) (cffi:null-pointer)))))

(defun opencl-read-float-cell (queue buffer)
  "Reads the single float from BUFFER and returns it."
  (cffi:with-foreign-object (result :float 1)
    (check-cl (cl-enqueue-read-buffer queue buffer 1 0 4 result 0 (cffi:null-pointer) (cffi:null-pointer)))
    (cffi:mem-aref result :float 0)))

(defun opencl-bind-cell-arg (kernel base-index buffer &key (byte-size 4) (offset 0))
  "Binds a Crisp cell to KERNEL starting at BASE-INDEX (3 args: parent ptr,
   byte_size, offset).  Reflects the post-:access-removal cell layout
   (3-tuple).  Sizes use :uint64 to match the kernel's i64 params on Windows."
  (cffi:with-foreign-objects ((arg0 :pointer) (arg1 :uint64) (arg2 :uint64))
    (setf (cffi:mem-ref arg0 :pointer) buffer)
    (setf (cffi:mem-ref arg1 :uint64) byte-size)
    (setf (cffi:mem-ref arg2 :uint64) offset)
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) (cffi:foreign-type-size :pointer) arg0))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 1) (cffi:foreign-type-size :uint64) arg1))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 2) (cffi:foreign-type-size :uint64) arg2))))

(defun opencl-launch-kernel-1d (queue kernel &key (global-size 1) (group-size 1))
  "Launches KERNEL with a 1D ND-range of GLOBAL-SIZE and waits for it to finish."
  (cffi:with-foreign-object (gs :size 1)
    (setf (cffi:mem-aref gs :size 0) global-size)
    (check-cl (cl-enqueue-ndrange-kernel queue kernel 1 (cffi:null-pointer) gs (cffi:null-pointer) 0 (cffi:null-pointer) (cffi:null-pointer))))
  (check-cl (cl-finish queue)))

;;; --- Phase 5b helpers: vectors + plain scalars -----------------------

(defun opencl-create-float-buffer (context n-elements)
  "Creates a read/write cl_mem buffer holding N-ELEMENTS single-float values."
  (cffi:with-foreign-object (err :int)
    (let ((buffer (cl-create-buffer context +CL-MEM-READ-WRITE+
                                    (* 4 n-elements)
                                    (cffi:null-pointer) err)))
      (check-cl (cffi:mem-ref err :int))
      buffer)))

(defun %vad-f32->f16-bits (x)
  "Encode a single-float X as the 16 bits of an IEEE-754 binary16, returned as an (unsigned-byte 16).

   Deliberately a small, naive, host-side encoder — this feeds test inputs, it is not on any hot
   path, so clarity beats cleverness.  It handles the cases a gradient spec can actually produce:

     - zero (either sign)                      -> signed zero
     - |x| >= 65520                            -> signed infinity (65520 is the round-to-nearest
                                                  cutoff, so 65504 still encodes finite)
     - normals                                 -> exponent rebiased 127 -> 15, mantissa rounded
                                                  to 10 bits, round-half-to-even
     - subnormals / underflow                  -> scaled into the fp16 subnormal range, or signed
                                                  zero below it
     - NaN                                     -> a quiet NaN

   Rounding is round-half-to-even, matching what the GPU would do converting the same value, so a
   spec's expected gradient does not shift depending on which side performed the narrowing."
  (let* ((f (cl:float x 1.0d0))
         (sign (if (or (minusp f) (and (zerop f) (minusp (cl:float-sign (cl:float x 1.0))))) 1 0))
         (a (abs f)))
    (cond
      ((sb-ext:float-nan-p (cl:float a 1.0)) (logior (ash sign 15) #x7E00))
      ((zerop a) (ash sign 15))
      ((>= a 65520.0d0) (logior (ash sign 15) #x7C00))
      (t
       (multiple-value-bind (signif expon) (cl:decode-float a)
         ;; decode-float gives signif in [1/2,1); shift to [1,2) so EXPON is the IEEE exponent.
         (let* ((m (* signif 2.0d0))
                (e (1- expon)))
           (cond
             ;; Normal range for binary16: exponent in [-14, 15].
             ((>= e -14)
              (let* ((frac (round (* (- m 1.0d0) 1024.0d0)))
                     (e2 e) (frac2 frac))
                ;; Rounding the mantissa can carry into the exponent (frac == 1024).
                (when (>= frac2 1024) (setf frac2 0) (incf e2))
                (if (> e2 15)
                    (logior (ash sign 15) #x7C00)
                    (logior (ash sign 15) (ash (+ e2 15) 10) frac2))))
             ;; Subnormal: value = frac/1024 * 2^-14.
             (t
              (let ((frac (round (* a (expt 2.0d0 24)))))   ; a / 2^-24
                (if (zerop frac)
                    (ash sign 15)
                    (logior (ash sign 15) (min frac 1023))))))))))))

(defun opencl-write-half-vector (queue buffer values)
  "Writes VALUES into BUFFER as IEEE binary16, two bytes per element."
  (let ((n (length values)))
    (cffi:with-foreign-object (data :uint16 n)
      (loop for v in values
            for i from 0
            do (setf (cffi:mem-aref data :uint16 i) (%vad-f32->f16-bits (cl:float v 1.0))))
      (check-cl (cl-enqueue-write-buffer queue buffer 1 0 (* 2 n) data
                                         0 (cffi:null-pointer) (cffi:null-pointer))))))

(defun l0-write-half-vector (queue buffer values)
  "Writes VALUES into the USM allocation BUFFER as IEEE binary16, two bytes per element."
  (declare (ignore queue))
  (loop for v in values
        for i from 0
        do (setf (cffi:mem-aref buffer :uint16 i) (%vad-f32->f16-bits (cl:float v 1.0)))))

(defun opencl-write-float-vector (queue buffer values)
  "Writes a list of float VALUES into BUFFER (one float per element)."
  (let ((n (length values)))
    (cffi:with-foreign-object (data :float n)
      (loop for v in values
            for i from 0
            do (setf (cffi:mem-aref data :float i) (cl:float v 1.0)))
      (check-cl (cl-enqueue-write-buffer queue buffer 1 0 (* 4 n) data
                                         0 (cffi:null-pointer) (cffi:null-pointer))))))

(defun opencl-read-float-vector (queue buffer n)
  "Reads N single-floats from BUFFER and returns them as a list."
  (cffi:with-foreign-object (data :float n)
    (check-cl (cl-enqueue-read-buffer queue buffer 1 0 (* 4 n) data
                                      0 (cffi:null-pointer) (cffi:null-pointer)))
    (loop for i from 0 below n
          collect (cffi:mem-aref data :float i))))

(defun opencl-read-float-vector-elem (queue buffer i)
  "Reads a single float at index I from BUFFER."
  (cffi:with-foreign-object (data :float 1)
    (check-cl (cl-enqueue-read-buffer queue buffer 1 (* 4 i) 4 data
                                      0 (cffi:null-pointer) (cffi:null-pointer)))
    (cffi:mem-aref data :float 0)))

(defun opencl-bind-vector-arg (kernel base-index buffer length)
  "Binds a 1D contiguous-compact float vector to KERNEL starting at BASE-INDEX.
   6 args: parent ptr, parent byte_size, offset, stride[0], extent[0], length.
   Sizes use :uint64 to match the kernel's i64 params on Windows."
  (cffi:with-foreign-objects ((arg0 :pointer)
                              (arg1 :uint64) (arg2 :uint64)
                              (arg3 :uint64) (arg4 :uint64) (arg5 :uint64))
    (setf (cffi:mem-ref arg0 :pointer) buffer
          (cffi:mem-ref arg1 :uint64) (* 4 length)  ; parent byte_size
          (cffi:mem-ref arg2 :uint64) 0             ; offset
          (cffi:mem-ref arg3 :uint64) 1             ; stride[0]
          (cffi:mem-ref arg4 :uint64) length        ; extent[0]
          (cffi:mem-ref arg5 :uint64) length)       ; length
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) (cffi:foreign-type-size :pointer) arg0))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 1) (cffi:foreign-type-size :uint64) arg1))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 2) (cffi:foreign-type-size :uint64) arg2))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 3) (cffi:foreign-type-size :uint64) arg3))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 4) (cffi:foreign-type-size :uint64) arg4))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 5) (cffi:foreign-type-size :uint64) arg5))))

(defun opencl-bind-matrix-arg (kernel base-index buffer rows cols)
  "Endeavor 145 (P6): binds a 2-D contiguous-compact row-major float matrix to KERNEL
   starting at BASE-INDEX.  9 args, in the order the tensor record declares its fields:
   parent ptr, parent byte_size, offset[0], offset[1], stride[0], stride[1],
   extent[0], extent[1], length.

   Row-major strides are (cols, 1).  An :align :compact tensor's `~` accessor ignores the
   strides, but the arguments still exist in the ABI and must be bound."
  (cffi:with-foreign-objects ((a0 :pointer) (a1 :uint64) (a2 :uint64) (a3 :uint64)
                              (a4 :uint64) (a5 :uint64) (a6 :uint64) (a7 :uint64)
                              (a8 :uint64))
    (setf (cffi:mem-ref a0 :pointer) buffer
          (cffi:mem-ref a1 :uint64) (* 4 rows cols)
          (cffi:mem-ref a2 :uint64) 0
          (cffi:mem-ref a3 :uint64) 0
          (cffi:mem-ref a4 :uint64) cols
          (cffi:mem-ref a5 :uint64) 1
          (cffi:mem-ref a6 :uint64) rows
          (cffi:mem-ref a7 :uint64) cols
          (cffi:mem-ref a8 :uint64) (* rows cols))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) (cffi:foreign-type-size :pointer) a0))
    (loop for k from 1 below 9
          for obj in (list a1 a2 a3 a4 a5 a6 a7 a8)
          do (check-cl (cl-set-kernel-arg kernel (+ base-index k)
                                          (cffi:foreign-type-size :uint64) obj)))))

(defun opencl-bind-uint64-scalar-arg (kernel arg-index value)
  "Binds a plain i64 / uint64 scalar at ARG-INDEX."
  (cffi:with-foreign-object (arg :uint64)
    (setf (cffi:mem-ref arg :uint64) value)
    (check-cl (cl-set-kernel-arg kernel arg-index (cffi:foreign-type-size :uint64) arg))))

(defun opencl-bind-float-scalar-arg (kernel arg-index value)
  "Binds a plain (unboxed) float32 scalar at ARG-INDEX.  Used for record
   field inputs that SROA into bare floats at the kernel boundary."
  (cffi:with-foreign-object (arg :float)
    (setf (cffi:mem-ref arg :float) (cl:float value 1.0))
    (check-cl (cl-set-kernel-arg kernel arg-index (cffi:foreign-type-size :float) arg))))

(defun opencl-bind-int32-scalar-arg (kernel arg-index value)
  "Binds a plain (unboxed) i32 scalar at ARG-INDEX.  Used for record
   field inputs declared `int` that SROA into bare i32 at the kernel boundary."
  (cffi:with-foreign-object (arg :int32)
    (setf (cffi:mem-ref arg :int32) value)
    (check-cl (cl-set-kernel-arg kernel arg-index (cffi:foreign-type-size :int32) arg))))

(defun opencl-bind-struct-by-value-arg (kernel arg-index fields total-bytes)
  "Binds a struct passed by value at ARG-INDEX.  FIELDS is a list of plists,
   each `(:value V :ftype :float|:int32 :offset BYTE-OFFSET)` in declaration
   order.  Packs the fields into TOTAL-BYTES of host memory and submits via
   clSetKernelArg.  Used for `def-struct` parameters at the kernel boundary
   (which are NOT SROA'd -- they cross the boundary as one struct value)."
  (cffi:with-foreign-object (data :uint8 total-bytes)
    ;; Zero initialise so any padding bytes are well-defined.
    (loop for i from 0 below total-bytes
          do (setf (cffi:mem-aref data :uint8 i) 0))
    (dolist (f fields)
      (let ((offset (getf f :offset))
            (ftype  (getf f :ftype))
            (value  (getf f :value)))
        (case ftype
          (:float
           (setf (cffi:mem-ref (cffi:inc-pointer data offset) :float)
                 (cl:float value 1.0)))
          (:int32
           (setf (cffi:mem-ref (cffi:inc-pointer data offset) :int32) value))
          ((:half :bfloat16) (%vad-pack-16bit data offset ftype value))   ; 225 (BUG 202)
          (t (error "opencl-bind-struct-by-value-arg: unsupported ftype ~A" ftype)))))
    (check-cl (cl-set-kernel-arg kernel arg-index total-bytes data))))

;;; === Entry Point =======================================================

;;; --- Input descriptor (phase 5b / phase A / phase B) ----------------
;;;
;;; Each input is classified into one of six kinds, controlling buffer
;;; allocation, arg-width, and FD strategy:
;;;
;;;   :scalar-float        -- wrapped (cell float),  3 fwd args, FD perturbs cell
;;;   :scalar-float-plain  -- plain float32,         1 fwd arg,  FD perturbs value
;;;                           (used for float record fields that SROA at boundary)
;;;   :scalar-int32-plain  -- plain i32,             1 fwd arg,  no FD (int grad = 0)
;;;                           (used for int record fields that SROA at boundary)
;;;   :scalar-ulong        -- plain i64,             1 fwd arg,  no FD (grad = 0)
;;;   :vector-float        -- 1D compact tensor,     6 fwd args, FD perturbs at :perturb-i
;;;   :struct-by-value     -- struct passed by value, 1 fwd arg,  FD perturbs each
;;;                           float field; grad is a single cell-of-shadow-struct
;;;                           with N*4 bytes of float fields (phase B).
;;;
;;; Heuristics from directive value + name:
;;;   - List value                          => :vector-float
;;;   - Dotted name + parent in :structs    => folded into :struct-by-value desc
;;;   - Integer value, dot in name          => :scalar-int32-plain (record field)
;;;   - Integer value, no dot               => :scalar-ulong (top-level scalar)
;;;   - Real value, dot in name             => :scalar-float-plain (record field)
;;;   - Real value, no dot                  => :scalar-float (cell-wrapped)

(defun %vad-flatten-values (value)
  "Endeavor 145 (P6): a matrix input's directive value is a list of ROW lists; the device
   buffer is flat row-major.  Flattens one level when needed, leaving a 1-D vector's value
   untouched, so the matrix and vector paths can share the FD / write code."
  (if (and (listp value) value (listp (first value)))
      (apply #'append value)
      value))

(defun %vad-classify-input (value at-points name)
  "Returns plist describing input kind given the parsed VALUE.
   AT-POINTS is the parser's at-points alist; used to attach :perturb-i."
  (cond
    ;; Endeavor 145 (P6): a list of LISTS is a 2-D matrix.  Checked before the vector
    ;; case, which would otherwise take it and report a length of ROWS.
    ((and (listp value) value (listp (first value)))
     (let ((at (cdr (assoc name at-points :test #'string=)))
           (rows (length value))
           (cols (length (first value))))
       (list :kind :matrix-float
             :rows rows
             :cols cols
             :length (* rows cols)
             ;; Endeavour 163: element width of the KERNEL PARAM this input feeds, so a 16-bit
             ;; operand is written as binary16 rather than as fp32 bit patterns.  NIL/absent
             ;; means 4-byte float, which is every pre-163 spec.
             :elem-bytes (cdr (assoc name *vad-input-elem-bytes* :test #'string-equal))
             ;; :perturb-i is the FLAT index; the directive gives (row col).
             :perturb-i (and at (consp at) (+ (* (first at) cols) (second at)))
             :perturb-rc at
             :arg-width 9
             :grad-arg-width 9)))
    ((listp value)
     (let ((at (cdr (assoc name at-points :test #'string=)))
           ;; Endeavour 228: an INTEGER vector input (CSR offsets, indices) -- the spec runner's
           ;; alist names its element :uint32 / :int32.  Taken only when it is one of those, so
           ;; a float (or half) vector keeps exactly the float writer it always had.
           (eb (cdr (assoc name *vad-input-elem-bytes* :test #'string-equal))))
       (list :kind :vector-float
             :length (length value)
             :elem-bytes (and (member eb '(:uint32 :int32)) eb)
             :perturb-i at
             :arg-width 6
             :grad-arg-width 6)))
    ((integerp value)
     (cond
       ;; Dotted name (e.g. "P.x") + integer value => record field of `int`
       ;; type, plain i32 at boundary; cell-of-float grad (4 bytes).
       ((find #\. name)
        (list :kind :scalar-int32-plain
              :perturb-i nil
              :arg-width 1
              :grad-arg-width 3))   ; cell-of-float grad
       (t
        (list :kind :scalar-ulong
              :perturb-i nil
              :arg-width 1
              :grad-arg-width 3))))   ; cell-of-double grad
    ((realp value)
     (cond
       ;; Dotted name (e.g. "P.x") => record field, plain float at boundary.
       ((find #\. name)
        (list :kind :scalar-float-plain
              :perturb-i nil
              :arg-width 1
              :grad-arg-width 3))   ; cell-of-float grad
       (t
        (list :kind :scalar-float
              :perturb-i nil
              :arg-width 3
              :grad-arg-width 3))))
    (t
     (error "VERIFY-AUTODIFF: cannot classify input ~A with value ~A"
            name value))))

(defun %vad-ftype-for-value (value)
  "Returns the host-side scalar type for a directive value: :float for reals,
   :int32 for integers.  Used when packing struct-by-value fields."
  (cond ((integerp value) :int32)
        ((realp value)    :float)
        (t (error "%vad-ftype-for-value: cannot classify value ~A" value))))

(defun %vad-dotted-parent (name)
  "If NAME contains a dot, returns the substring before the first dot.
   Otherwise returns NIL."
  (let ((dot (position #\. name)))
    (and dot (subseq name 0 dot))))

(defun %vad-read-y (queue output-buf output-vec-length)
  "Reads the kernel's output as a scalar y value.  For cell outputs this is
   just the cell value.  For vector outputs (107) it is the sum of all
   elements — equivalent to dot(output, all-ones-seed), which makes f(A)
   scalar and matches the backward's all-ones gradient seed.
   Endeavour 223: for a soa-vector output (*VAD-OUTPUT-SOA*) it is the sum of
   every member's every element, by the same convention."
  (cond
    (*vad-output-soa*
     (%vad-soa-sum queue output-buf (getf *vad-output-soa* :sum-starts)
                   (getf *vad-output-soa* :n) (getf *vad-output-soa* :footprint)
                   (or (getf *vad-output-soa* :step) 4)
                   (getf *vad-output-soa* :sum-types)     ; 225 (BUG 202)
                   (getf *vad-output-soa* :sum-steps)))
    ((and output-vec-length *vad-output-double*)   ; 223: a double vector output
     (cffi:with-foreign-object (data :double output-vec-length)
       (read-bytes-from-buffer queue output-buf data (* 8 output-vec-length))
       (loop for i from 0 below output-vec-length
             sum (cffi:mem-aref data :double i))))
    (output-vec-length
      (cffi:with-foreign-object (data :float output-vec-length)
        (read-bytes-from-buffer queue output-buf data (* 4 output-vec-length))
        (loop for i from 0 below output-vec-length
              sum (cffi:mem-aref data :float i))))
    (t (read-float-cell queue output-buf))))

(defun %vad-zero-output (queue output-buf output-vec-length)
  "Zeros the output buffer (cell, vector, or -- endeavour 223 -- soa-vector)."
  (cond
    (*vad-output-soa*
     (%vad-zero-bytes queue output-buf (getf *vad-output-soa* :footprint)))
    ((and output-vec-length *vad-output-double*)   ; 223
     (%vad-zero-bytes queue output-buf (* 8 output-vec-length)))
    (output-vec-length
      (write-float-vector queue output-buf
                          (make-list output-vec-length :initial-element 0.0)))
    (t (write-float-cell queue output-buf 0.0))))

(defun %vad-seed-grad-output (queue grad-buf output-vec-length seed-value)
  "Writes the backward gradient seed: SEED-VALUE for a cell output, or
   SEED-VALUE replicated across all elements for a vector output.
   Endeavour 223: for a soa-vector output, SEED-VALUE in every member of the
   seed's own (S_ADJ) layout."
  (cond
    (*vad-output-soa*
     (%vad-soa-fill queue grad-buf (getf *vad-output-soa* :seed-starts)
                    (getf *vad-output-soa* :n) (getf *vad-output-soa* :grad-footprint)
                    seed-value (or (getf *vad-output-soa* :grad-step) 4)))
    ((and output-vec-length *vad-output-double*)   ; 223
     (%vad-write-doubles queue grad-buf (make-list output-vec-length :initial-element seed-value)))
    (output-vec-length
      (write-float-vector queue grad-buf
                          (make-list output-vec-length :initial-element seed-value)))
    (t (write-float-cell queue grad-buf seed-value))))

;;; ----------------------------------------------------------------------
;;; Endeavour 223 -- soa-vector inputs.  tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md
;;; A soa-vector input is ONE device buffer holding one field array per member, bound as 7 kernel
;;; args: PTR, BYTE_SIZE, OFFSET (bytes), START, LENGTH, PITCH, STRIDE.  The runner's view is the
;;; hoist's: compact -- offset 0, start 0, pitch = length = N, stride 1.  The first three slots are
;;; exactly a cell's, so binding is BIND-CELL-ARG plus four uint64 slots on every runtime.  The
;;; member layout is the compiler's own :soa-layout plan (read from the backward .metacrisp by the
;;; spec runner); the gradient soa-vector has its own plan (struct S_ADJ).
;;; ----------------------------------------------------------------------

(defun %vad-soa-field-starts (plan n)
  "Endeavour 223: the byte start of each member's field array for field arrays of N elements,
   and the footprint.  The arithmetic of the hoist's NAME_field_start lambda and the compiler's
   %soa-layout-form: each array starts at the previous end, aligned up only where :pad-p says so.
   Returns (values STARTS FOOTPRINT)."
  ;; Endeavour 224: a vector of structs (AoS) plan gives each member's :start in the struct and its
  ;; :step (the struct's size); its members interleave, so the footprint is N structs.
  (when (and plan (getf (first plan) :start))
    (return-from %vad-soa-field-starts
      (values (mapcar (lambda (p) (getf p :start)) plan) (* n (getf (first plan) :step)))))
  (let ((off 0) (starts nil))
    (dolist (p plan)
      (when (getf p :pad-p)
        (let ((a (getf p :align)))
          (setf off (* a (ceiling off a)))))
      (push off starts)
      (incf off (* n (getf p :size))))
    (values (nreverse starts) off)))

(defun %vad-f32->bf16-bits (x)
  "Endeavour 223 (BUG 191): encode a single-float X as the 16 bits of a bfloat16 -- the top half of
   its binary32, rounded to nearest-even -- returned as an (unsigned-byte 16).  NaN becomes a quiet
   NaN.  Host-side, for test inputs only."
  (let* ((f (cl:float x 1.0))
         (bits (logand #xFFFFFFFF (sb-kernel:single-float-bits f))))
    (if (sb-ext:float-nan-p f)
        (logior (logand (ash bits -16) #x8000) #x7FC0)
        (logand #xFFFF
                (ash (+ bits #x7FFF (logand (ash bits -16) 1)) -16)))))

(defun %vad-f16-bits->f32 (bits)
  "Endeavour 225 (BUG 202): decode the 16 bits of an IEEE-754 binary16 (an (unsigned-byte 16)) to a
   single-float.  Zero, subnormals, normals, infinities and NaN.  Host-side, for reading a 16-bit
   member of a test OUTPUT -- the inverse of %vad-f32->f16-bits."
  (let ((s (if (logbitp 15 bits) -1.0 1.0))
        (e (ldb (byte 5 10) bits))
        (m (ldb (byte 10 0) bits)))
    (cond ((= e 0)  (* s (scale-float (cl:float m 1.0) -24)))
          ((= e 31) (if (= m 0)
                        (if (< s 0) sb-ext:single-float-negative-infinity
                            sb-ext:single-float-positive-infinity)
                        (- sb-ext:single-float-positive-infinity
                           sb-ext:single-float-positive-infinity)))
          (t (* s (scale-float (cl:float (+ 1024 m) 1.0) (- e 25)))))))

(defun %vad-bf16-bits->f32 (bits)
  "Endeavour 225 (BUG 202): decode the 16 bits of a bfloat16 to a single-float -- they are the top
   half of a binary32.  The inverse of %vad-f32->bf16-bits."
  (sb-kernel:make-single-float
   (let ((u (ash (logand bits #xFFFF) 16)))
     (if (logbitp 31 u) (- u (ash 1 32)) u))))

(defun %vad-pack-16bit (ptr offset ftype value)
  "Endeavour 225 (BUG 202): writes VALUE at byte OFFSET of PTR as the 2-byte encoding FTYPE names
   (:half or :bfloat16).  The by-value struct binders use it for a 16-bit member: writing it as a
   4-byte float handed the kernel h = 0 and clobbered the next member."
  (setf (cffi:mem-ref (cffi:inc-pointer ptr offset) :uint16)
        (ecase ftype
          (:half     (%vad-f32->f16-bits  (cl:float value 1.0)))
          (:bfloat16 (%vad-f32->bf16-bits (cl:float value 1.0))))))

(defun %vad-read-member-real (raw offset store-type)
  "Endeavour 225 (BUG 202): the value at byte OFFSET of RAW, a member of STORE-TYPE (:float, :half or
   :bfloat16, from %vad-soa-store-type), as a real -- a 16-bit member decoded."
  (ecase store-type
    (:float    (cffi:mem-ref raw :float offset))
    (:half     (%vad-f16-bits->f32  (cffi:mem-ref raw :uint16 offset)))
    (:bfloat16 (%vad-bf16-bits->f32 (cffi:mem-ref raw :uint16 offset)))))

(defun %vad-member-ftype-and-size (type)
  "Endeavour 225 (BUG 202): for a by-value struct member of Crisp TYPE (a symbol from the
   metacrisp), its packing ftype and its size in bytes, as two values: float -> :float 4,
   half / bfloat16 -> 2, int / uint / bool -> :int32 4.  NIL for anything else (the runner then
   keeps its old 4-bytes-per-field packing for the whole struct)."
  (let ((n (and (symbolp type) (symbol-name type))))
    (cond ((null n) nil)
          ((string-equal n "FLOAT")    (values :float 4))
          ((string-equal n "HALF")     (values :half 2))
          ((string-equal n "BFLOAT16") (values :bfloat16 2))
          ((member n '("INT" "UINT" "BOOL") :test #'string-equal) (values :int32 4))
          (t nil))))

(defun %vad-struct-layout (members)
  "Endeavour 225 (BUG 202): the natural (C) layout of a by-value struct whose MEMBERS are
   ((NAME-STRING . TYPE) ...) in declaration order: each member at the next multiple of its own
   size, the struct rounded up to its largest member.  That is the layout the compiler and the
   hoists use.  Returns (values ROWS TOTAL-BYTES), ROWS being ((NAME FTYPE OFFSET INDEX) ...), or
   NIL when a member's type is not one %vad-member-ftype-and-size knows."
  (let ((offset 0) (max-align 1) (rows nil))
    (loop for (name . type) in members
          for index from 0
          do (multiple-value-bind (ftype size) (%vad-member-ftype-and-size type)
               (unless ftype (return-from %vad-struct-layout nil))
               (setf offset (* size (ceiling offset size))
                     max-align (max max-align size))
               (push (list name ftype offset index) rows)
               (incf offset size)))
    (values (nreverse rows) (* max-align (ceiling offset max-align)))))

(defun %vad-soa-store-type (p)
  "Endeavour 223: the kind a soa member plan P's values are written as: the CFFI types :float,
   :double and the 8/16/32-bit integers, or :half / :bfloat16 (BUG 191), which are written as
   2-byte bit patterns (%vad-f32->f16-bits / %vad-f32->bf16-bits).  Anything else (small vectors)
   is a clear error rather than mis-sized bytes.  The plan's :size must agree with the type."
  (let* ((tn (string-upcase (princ-to-string (getf p :type))))
         (ctype (cond ((string= tn "FLOAT") :float)
                      ((string= tn "DOUBLE") :double)
                      ((string= tn "HALF") :half)
                      ((string= tn "BFLOAT16") :bfloat16)
                      ((member tn '("INT" "INT32") :test #'string=) :int32)
                      ((member tn '("UINT" "UINT32") :test #'string=) :uint32)
                      ((member tn '("SHORT" "INT16") :test #'string=) :int16)
                      ((member tn '("USHORT" "UINT16") :test #'string=) :uint16)
                      ((member tn '("CHAR" "INT8") :test #'string=) :int8)
                      ((member tn '("UCHAR" "UINT8") :test #'string=) :uint8))))
    (unless (and ctype (= (getf p :size)
                          (if (member ctype '(:half :bfloat16)) 2 (cffi:foreign-type-size ctype))))
      (error "VERIFY-AUTODIFF: soa-vector member ~a of type ~(~a~) (~d bytes) is not supported by the runner yet; float / double / half / bfloat16 / 8-16-32-bit int members only."
             (getf p :name) tn (getf p :size)))
    ctype))

(defun %vad-soa-real-member-p (p)
  "Endeavour 223: T when soa member plan P is a floating member (float / double / half / bfloat16)
   -- one that is finite-differenced.  Integer members are not (as for a struct's int field)."
  (member (%vad-soa-store-type p) '(:float :double :half :bfloat16)))

(defun %vad-soa-write (queue buffer plan n footprint member-values)
  "Endeavour 223: writes a soa-vector input's whole buffer image.  MEMBER-VALUES is a list
   parallel to PLAN, each a list of N values; each is converted to its member's type.  A half or
   bfloat16 member is written as its 2-byte encoding (BUG 191), so a spec's values and its FD step
   h= should be exactly representable at 16 bits."
  (let ((starts (%vad-soa-field-starts plan n)))
    (cffi:with-foreign-object (raw :uint8 footprint)
      (loop for i from 0 below footprint do (setf (cffi:mem-aref raw :uint8 i) 0))
      (loop for p in plan
            for start in starts
            for vals in member-values
            for ctype = (%vad-soa-store-type p)
            do (loop for v in vals
                     for i from 0
                     do (let ((at (+ start (* i (or (getf p :step) (getf p :size))))))  ; 224: AoS :step
                          (case ctype
                            (:half (setf (cffi:mem-ref raw :uint16 at) (%vad-f32->f16-bits v)))
                            (:bfloat16 (setf (cffi:mem-ref raw :uint16 at) (%vad-f32->bf16-bits v)))
                            (t (setf (cffi:mem-ref raw ctype at)
                                     (ecase ctype
                                       (:float (cl:float v 1.0))
                                       (:double (cl:float v 1d0))
                                       ((:int32 :uint32 :int16 :uint16 :int8 :uint8) (round v)))))))))
      (write-bytes-to-buffer queue buffer raw footprint))))

(defun %vad-soa-bind (kernel base buffer footprint n &optional aos)
  "Endeavour 223: binds a compact soa-vector of N elements over BUFFER (FOOTPRINT bytes) as the
   7 args at BASE: PTR BYTE_SIZE OFFSET (a cell's three), then START LENGTH PITCH STRIDE.
   Endeavour 224: with AOS, a compact vector of N structs instead -- the 6 args of a rank-1
   tensor: PTR BYTE_SIZE OFFSET, then STRIDE 1, EXTENT N, LENGTH N."
  (when aos
    (bind-cell-arg kernel base buffer :byte-size footprint :offset 0)
    (bind-uint64-scalar-arg kernel (+ base 3) 1)
    (bind-uint64-scalar-arg kernel (+ base 4) n)
    (bind-uint64-scalar-arg kernel (+ base 5) n)
    (return-from %vad-soa-bind nil))
  (bind-cell-arg kernel base buffer :byte-size footprint :offset 0)
  (bind-uint64-scalar-arg kernel (+ base 3) 0)    ; START
  (bind-uint64-scalar-arg kernel (+ base 4) n)    ; LENGTH
  (bind-uint64-scalar-arg kernel (+ base 5) n)    ; PITCH (elements)
  (bind-uint64-scalar-arg kernel (+ base 6) 1))   ; STRIDE

(defun %vad-read-real-at (queue buffer byte-offset ctype)
  "Endeavour 223: the :float or :double at BYTE-OFFSET of runtime BUFFER, as a Lisp float."
  (let ((n (+ byte-offset (cffi:foreign-type-size ctype))))
    (cffi:with-foreign-object (raw :uint8 n)
      (read-bytes-from-buffer queue buffer raw n)
      (cffi:mem-ref raw ctype byte-offset))))

(defun %vad-write-doubles (queue buffer values)
  "Endeavour 223: writes VALUES as consecutive doubles into runtime BUFFER."
  (let ((n (length values)))
    (cffi:with-foreign-object (raw :double (max n 1))
      (loop for v in values for i from 0
            do (setf (cffi:mem-aref raw :double i) (cl:float v 1d0)))
      (write-bytes-to-buffer queue buffer raw (* 8 n)))))

(defun %vad-bind-double-vector (kernel base buffer n)
  "Endeavour 223: binds a 1-D compact DOUBLE vector of N elements over BUFFER as the 6 args at
   BASE -- ptr, parent byte_size (8N), offset 0 (a cell's three), then stride 1, extent N,
   length N.  BIND-VECTOR-ARG cannot: it writes a byte_size of 4N on every runtime."
  (bind-cell-arg kernel base buffer :byte-size (* 8 n) :offset 0)
  (bind-uint64-scalar-arg kernel (+ base 3) 1)
  (bind-uint64-scalar-arg kernel (+ base 4) n)
  (bind-uint64-scalar-arg kernel (+ base 5) n))

(defun %vad-zero-bytes (queue buffer nbytes)
  "Endeavour 223: zeroes NBYTES of runtime BUFFER."
  (cffi:with-foreign-object (data :uint8 nbytes)
    (loop for i from 0 below nbytes do (setf (cffi:mem-aref data :uint8 i) 0))
    (write-bytes-to-buffer queue buffer data nbytes)))

(defun %vad-output-soa-info (output-soa soa-layouts)
  "Endeavour 223: the *VAD-OUTPUT-SOA* plist for OUTPUT-SOA (NAME . N), from its layout plans in
   SOA-LAYOUTS.  f is the sum of the output's FLOAT members (:sum-starts), and a seed of ones is
   written into exactly those members' gradients (:seed-starts; every other gradient member is
   seeded 0).  An integer member (8-32 bit) is allowed but left out of f: it carries no gradient,
   so its gradient member (float, in the S_ADJ struct) gets seed 0, matching finite differences.
   Endeavour 225 (BUG 202): a half / bfloat16 member is summed too, decoded (:sum-types), and its
   float gradient member seeded 1.
   Double members, and a gradient member that is not a 4-byte float, are refused."
  (let* ((name (car output-soa))
         (n (cdr output-soa))
         (layouts (cdr (assoc name soa-layouts :test #'string-equal)))
         (plan (getf layouts :fwd))
         (grad-plan (getf layouts :bwd)))
    (unless (and plan grad-plan)
      (error "VERIFY-AUTODIFF: output-soa=~a has no layout plan (is ~a the kernel's soa-vector &out?)"
             name name))
    (dolist (p plan)
      (when (eq (%vad-soa-store-type p) :double)
        (error "VERIFY-AUTODIFF: output-soa ~a has member ~a of type ~(~a~); float, 16-bit float and integer members only."
               name (getf p :name) (getf p :type))))
    (dolist (p grad-plan)
      (unless (eq (%vad-soa-store-type p) :float)
        (error "VERIFY-AUTODIFF: output-soa ~a's gradient member ~a is ~(~a~); a float gradient only."
               name (getf p :name) (getf p :type))))
    (multiple-value-bind (starts footprint) (%vad-soa-field-starts plan n)
      (multiple-value-bind (grad-starts grad-footprint) (%vad-soa-field-starts grad-plan n)
        (let* ((summed '(:float :half :bfloat16))   ; 225 (BUG 202): 16-bit members too
               (float-names (loop for p in plan
                                  when (member (%vad-soa-store-type p) summed)
                                    collect (string (getf p :name))))
               (sum-starts (loop for p in plan for s in starts
                                 when (member (%vad-soa-store-type p) summed) collect s))
               (sum-types (loop for p in plan
                                when (member (%vad-soa-store-type p) summed)
                                  collect (%vad-soa-store-type p)))
               (seed-starts (loop for p in grad-plan for s in grad-starts
                                  when (member (string (getf p :name)) float-names :test #'string-equal)
                                    collect s)))
          (unless (= (length seed-starts) (length sum-starts))
            (error "VERIFY-AUTODIFF: output-soa ~a: the gradient plan's members do not match the float members ~a."
                   name float-names))
          (list :name name :n n
                :plan plan :starts starts :footprint footprint
                :sum-starts sum-starts :sum-types sum-types :seed-starts seed-starts
                ;; 225 (BUG 202): a soa-vector's member arrays step by the member's own size (a
                ;; 16-bit member's elements are 2 bytes apart); a vector of structs' by the struct.
                :sum-steps (let ((aos-step (getf (first plan) :step)))
                             (mapcar (lambda (ty) (or aos-step (if (eq ty :float) 4 2))) sum-types))
                :grad-plan grad-plan :grad-starts grad-starts :grad-footprint grad-footprint
                ;; Endeavour 224: a vector of structs output -- 6-arg binds, members STEP apart.
                :aos (and (getf (first plan) :start) t)
                :step (getf (first plan) :step)
                :grad-step (getf (first grad-plan) :step)))))))

(defun %vad-soa-sum (queue buffer starts n footprint &optional (step 4) types steps)
  "Endeavour 223: the sum of N floats at each byte offset in STARTS of BUFFER (FOOTPRINT bytes).
   Endeavour 224: STEP bytes apart (4, or a vector of structs' struct size).
   Endeavour 225 (BUG 202): TYPES, parallel to STARTS, gives each start's store type (:float,
   :half, :bfloat16); a 16-bit member is decoded.  NIL means all floats, as before.  STEPS, also
   parallel, overrides STEP per start (a soa-vector's 16-bit member array steps by 2)."
  (cffi:with-foreign-object (raw :uint8 footprint)
    (read-bytes-from-buffer queue buffer raw footprint)
    (loop for s in starts
          for k from 0
          for ty = (or (nth k types) :float)
          for st = (or (nth k steps) step)
          sum (loop for i from 0 below n
                    sum (%vad-read-member-real raw (+ s (* st i)) ty)))))

(defun %vad-soa-fill (queue buffer starts n footprint value &optional (step 4))
  "Endeavour 223: writes VALUE into N floats at each byte offset in STARTS of BUFFER, zero elsewhere.
   Endeavour 224: STEP bytes apart (4, or a vector of structs' struct size)."
  (cffi:with-foreign-object (raw :uint8 footprint)
    (loop for i from 0 below footprint do (setf (cffi:mem-aref raw :uint8 i) 0))
    (dolist (s starts)
      (loop for i from 0 below n
            do (setf (cffi:mem-ref raw :float (+ s (* step i))) (cl:float value 1.0))))
    (write-bytes-to-buffer queue buffer raw footprint)))

(defun %vad-finalize-soa-desc (d members at-points soa-layouts)
  "Endeavour 223: the complete :soa-float descriptor for the skeleton D, given its directive
   MEMBERS (plists :name \"sv.x\" :field \"x\" :value (..)) and the spec's SOA-LAYOUTS alist
   (NAME -> (:fwd PLAN :bwd PLAN)).  Orders the members by the plan, and refuses a directive that
   does not give every member exactly once, members of unequal length, or a gradient plan whose
   members are not floats -- each of which would otherwise bind or read the wrong bytes."
  (let* ((name (getf d :name))
         (layouts (cdr (assoc name soa-layouts :test #'string-equal)))
         (plan (getf layouts :fwd))
         (grad-plan (getf layouts :bwd)))
    (unless (and plan grad-plan)
      (error "VERIFY-AUTODIFF: soa=~a has no layout plan (is ~a a soa-vector parameter of the kernel?)"
             name name))
    (let ((plan-names (mapcar (lambda (p) (getf p :name)) plan))
          (given (mapcar (lambda (m) (getf m :field)) members)))
      (unless (and (= (length plan-names) (length given))
                   (every (lambda (pn) (member pn given :test #'string-equal)) plan-names))
        (error "VERIFY-AUTODIFF: soa-vector ~a has members (~{~a~^ ~}); the directive gives (~{~a~^ ~}).  Give each member once, as ~a.<member>=[...]."
               name plan-names given name)))
    (let* ((ordered (mapcar (lambda (p)
                              (find (getf p :name) members
                                    :key (lambda (m) (getf m :field)) :test #'string-equal))
                            plan))
           (n (length (getf (first ordered) :value))))
      (unless (every (lambda (m) (= n (length (getf m :value)))) ordered)
        (error "VERIFY-AUTODIFF: soa-vector ~a's members must all have the same length; got ~{~a~^ ~}."
               name (mapcar (lambda (m) (length (getf m :value))) ordered)))
      (unless (equalp (mapcar (lambda (p) (getf p :name)) plan)
                      (mapcar (lambda (p) (getf p :name)) grad-plan))
        (error "VERIFY-AUTODIFF: soa-vector ~a and its gradient list different members (~{~a~^ ~} vs ~{~a~^ ~})."
               name (mapcar (lambda (p) (getf p :name)) plan)
               (mapcar (lambda (p) (getf p :name)) grad-plan)))
      (dolist (gp grad-plan)
        ;; Not %vad-soa-real-member-p: a 16-bit GRADIENT member is BUG 191 (the S_ADJ member of a
        ;; half / bfloat16 member is float), and %vad-read-real-at reads CFFI floats only.
        (unless (member (%vad-soa-store-type gp) '(:float :double))
          (error "VERIFY-AUTODIFF: the gradient of soa-vector ~a has member ~a of type ~(~a~); the runner reads float / double gradients only."
                 name (getf gp :name) (getf gp :type))))
      (multiple-value-bind (starts footprint) (%vad-soa-field-starts plan n)
        (multiple-value-bind (grad-starts grad-footprint) (%vad-soa-field-starts grad-plan n)
          (declare (ignore starts))
          (list :name name
                :value nil
                :kind :soa-float
                :aos (and (getf (first plan) :start) t)   ; 224: a vector of structs
                :length n
                :perturb-i (cdr (assoc name at-points :test #'string=))
                :arg-width (if (getf (first plan) :start) 6 7)
                :fwd-arg-base (getf d :fwd-arg-base)
                :bwd-arg-base (getf d :bwd-arg-base)
                :grad-arg-width (if (getf (first plan) :start) 6 7)
                :grad-arg-base nil
                :buffer nil
                :grad-buffer nil
                :plan plan
                :grad-plan grad-plan
                :members ordered
                :footprint footprint
                :grad-starts grad-starts
                :grad-footprint grad-footprint))))))

(defun %vad-make-descriptors (inputs at-points &optional structs output-vec-length
                                                        output-mat-dims
                              &key (fwd-prefix-args 0) (bwd-prefix-args 0)
                                   soas soa-layouts struct-members)
  "Builds the per-input descriptor list, threading cumulative arg offsets.

   Endeavour 225 (BUG 202): STRUCT-MEMBERS is an alist PARENT -> ((MEMBER-NAME . TYPE) ...), the
   by-value struct's members from the metacrisp; with it each struct is packed at its real layout
   (%vad-finalize-struct-desc), so 16-bit members work.  Without it, 4 bytes per field as before.

   STRUCTS is a list of parent-name strings declared as `struct=...` in
   the directive.  Any input whose dotted-name parent appears in STRUCTS
   is folded into a single :struct-by-value descriptor (one kernel arg
   carrying the packed struct value, plus a single shadow-struct grad
   cell as &out).  Inputs not folded keep their normal classification.

   Each descriptor is a plist with these keys pre-allocated:
     :name :value :kind :length :perturb-i
     :arg-width :fwd-arg-base :bwd-arg-base
     :grad-arg-width :grad-arg-base
     :buffer :grad-buffer
   And for :struct-by-value also:
     :fields :total-bytes :grad-bytes

   Returns (values DESCRIPTORS OUTPUT-FWD-BASE OUTPUT-BWD-BASE
                   GRAD-OUTPUT-BWD-BASE)."
  (let ((descs nil)
        ;; Both bases start at their respective prefix counts so any
        ;; implicit local-scratch vectors at the head of the kernel
        ;; signature are accounted for before user-declared inputs.
        (fwd-base fwd-prefix-args)
        (bwd-base bwd-prefix-args)
        (struct-descs-by-name (make-hash-table :test 'equal))
        ;; Endeavour 223: soa-vector name -> its directive members, in directive order.
        (soa-members (make-hash-table :test 'equalp)))
    (dolist (entry inputs)
      (let* ((name (car entry))
             (value (cdr entry))
             (parent (%vad-dotted-parent name))
             (is-soa-member (and parent (member parent soas :test #'string-equal)))
             (is-struct-field (and parent (member parent structs :test #'string=))))
        (cond
          (is-soa-member
           ;; Endeavour 223: the first member opens the descriptor (7 args); the rest only
           ;; collect.  The full descriptor is built after the loop, from the layout plan.
           (unless (listp value)
             (error "VERIFY-AUTODIFF: soa-vector member ~a needs a vector value [..], got ~a" name value))
           (multiple-value-bind (members seen) (gethash parent soa-members)
             (unless seen
               (push (list :name parent :kind :soa-float
                           :fwd-arg-base fwd-base :bwd-arg-base bwd-base)
                     descs)
               ;; Endeavour 224: a vector of structs (its plan has member :start's) binds 6 args.
               (let ((w (if (getf (first (getf (cdr (assoc parent soa-layouts :test #'string-equal)) :fwd))
                                  :start)
                            6 7)))
                 (incf fwd-base w)
                 (incf bwd-base w)))
             (setf (gethash parent soa-members)
                   (append members
                           (list (list :name name
                                       :field (subseq name (1+ (length parent)))
                                       :value value))))))
          (is-struct-field
           ;; Either start a new struct descriptor or extend an existing one.
           (let* ((field-name name)
                  (field-only-name (subseq name (1+ (length parent))))
                  (ftype (%vad-ftype-for-value value))
                  (existing (gethash parent struct-descs-by-name)))
             (cond
               (existing
                (let* ((fields (getf existing :fields))
                       (next-offset (* 4 (length fields)))
                       (new-field (list :name field-name
                                        :field field-only-name
                                        :value value
                                        :ftype ftype
                                        :offset next-offset)))
                  (setf (getf existing :fields)
                        (append fields (list new-field)))
                  (setf (getf existing :total-bytes)
                        (+ 4 (getf existing :total-bytes)))
                  (setf (getf existing :grad-bytes)
                        (+ 4 (getf existing :grad-bytes)))))
               (t
                (let ((sd (list :name parent
                                :value nil
                                :kind :struct-by-value
                                :length nil
                                :perturb-i nil
                                :arg-width 1
                                :fwd-arg-base fwd-base
                                :bwd-arg-base bwd-base
                                :grad-arg-width 3
                                :grad-arg-base nil
                                :buffer nil
                                :grad-buffer nil
                                :fields (list (list :name field-name
                                                    :field field-only-name
                                                    :value value
                                                    :ftype ftype
                                                    :offset 0))
                                :total-bytes 4
                                :grad-bytes 4)))
                  (setf (gethash parent struct-descs-by-name) sd)
                  (push sd descs)
                  (incf fwd-base 1)
                  (incf bwd-base 1))))))
          (t
           (let ((cls (%vad-classify-input value at-points name)))
             (push (list :name name
                         :value value
                         :kind (getf cls :kind)
                         :length (getf cls :length)
                         :rows (getf cls :rows)
                         :cols (getf cls :cols)
                         ;; Endeavour 163: carry the param's element width through.  This list
                         ;; copies SELECTED keys out of CLS rather than merging it, so a new
                         ;; key is invisible unless it is named here.
                         :elem-bytes (getf cls :elem-bytes)
                         :perturb-i (getf cls :perturb-i)
                         :perturb-rc (getf cls :perturb-rc)
                         :arg-width (getf cls :arg-width)
                         :fwd-arg-base fwd-base
                         :bwd-arg-base bwd-base
                         :grad-arg-width (getf cls :grad-arg-width)
                         :grad-arg-base nil
                         :buffer nil
                         :grad-buffer nil)
                   descs)
             (incf fwd-base (getf cls :arg-width))
             (incf bwd-base (getf cls :arg-width)))))))
    (setf descs (nreverse descs))
    ;; Endeavour 223: replace each soa skeleton with its full descriptor.
    (setf descs (mapcar (lambda (d)
                          (if (eq (getf d :kind) :soa-float)
                              (%vad-finalize-soa-desc d (gethash (getf d :name) soa-members)
                                                      at-points soa-layouts)
                              d))
                        descs))
    ;; Endeavour 225 (BUG 202): lay each by-value struct out from its real member types.
    (setf descs (mapcar (lambda (d)
                          (if (eq (getf d :kind) :struct-by-value)
                              (%vad-finalize-struct-desc
                               d (cdr (assoc (getf d :name) struct-members :test #'string-equal)))
                              d))
                        descs))
    ;; Output is either a cell (3 args: ptr, byte-size, offset) or a
    ;; 1D-compact vector (6 args: ptr, byte-size, offset, stride, extent, length).
    ;; output-vec-length non-nil triggers the vector ABI for the output AND
    ;; its grad (107: per-element kernels need a vector seed).
    (let* ((output-width (cond (*vad-output-soa* (if (getf *vad-output-soa* :aos) 6 7))   ; 223, 224
                               (output-mat-dims 9) (output-vec-length 6) (t 3)))
           (output-fwd-base fwd-base)
           (output-bwd-base bwd-base)
           (grad-output-bwd-base (+ output-bwd-base output-width))
           (grad-input-base     (+ grad-output-bwd-base output-width)))
      (let ((cur grad-input-base))
        (dolist (d descs)
          (setf (getf d :grad-arg-base) cur)
          (incf cur (getf d :grad-arg-width))))
      (values descs output-fwd-base output-bwd-base grad-output-bwd-base))))

(defun %vad-finalize-struct-desc (d members)
  "Endeavour 225 (BUG 202): D, a :struct-by-value descriptor, laid out from MEMBERS -- the struct's
   ((NAME-STRING . TYPE) ...) in declaration order, from the backward metacrisp (spec runner's
   %vad-read-struct-members).  Each directive field gets its member's ftype (a half member is packed
   as 2 bytes of binary16, not a 4-byte float), its real byte offset, and :grad-offset, its offset
   in the all-float shadow struct (4 * the member's index).  :total-bytes is the real struct size and
   :grad-bytes the shadow's.  D is returned unchanged when MEMBERS is NIL or has a type the runner
   cannot pack (the old 4-bytes-per-field packing, which every float/int struct already used)."
  (multiple-value-bind (rows total) (and members (%vad-struct-layout members))
    (if (null rows)
        d
        (let ((fields (mapcar
                       (lambda (f)
                         (let ((row (find (getf f :field) rows :key #'first :test #'string-equal)))
                           (unless row
                             (error "VERIFY-AUTODIFF: struct ~a has no member ~a (members: ~{~a~^ ~})."
                                    (getf d :name) (getf f :field) (mapcar #'first rows)))
                           (destructuring-bind (name ftype offset index) row
                             (declare (ignore name))
                             (list* :ftype ftype :offset offset :grad-offset (* 4 index)
                                    (loop for (k v) on f by #'cddr
                                          unless (member k '(:ftype :offset :grad-offset))
                                            append (list k v))))))
                       (getf d :fields))))
          (list* :fields fields :total-bytes total :grad-bytes (* 4 (length rows))
                 (loop for (k v) on d by #'cddr
                       unless (member k '(:fields :total-bytes :grad-bytes))
                         append (list k v)))))))

(defun %vad-desc-extents-strides (desc)
  "The described tensor's extents and compact row-major strides, in ELEMENT
   units and outermost-first — the same numbers BIND-MATRIX-ARG /
   BIND-VECTOR-ARG write into its tensor record.  Used to encode a
   CUtensorMap over an input the runner has already allocated."
  (case (getf desc :kind)
    (:matrix-float
     (let ((rows (getf desc :rows)) (cols (getf desc :cols)))
       (values (list rows cols) (list cols 1))))
    (:vector-float
     (let ((n (getf desc :length)))
       (values (list n) (list 1))))
    (t (error "VERIFY-AUTODIFF: a CUtensorMap can only describe a vector or matrix input; ~A is ~A"
              (getf desc :name) (getf desc :kind)))))

(defun %vad-bind-implicit-param (kernel p descs)
  "Bind one implicit kernel parameter P (a plist from
   %VAD-READ-IMPLICIT-PARAMS) on KERNEL.

   Endeavor 147: a :kind :tensor-map param is the CUtensorMap descriptor a
   Hopper `:block` kernel takes; it is encoded over the DESCRIBED input's
   buffer rather than allocated as scratch.  Everything else is a local
   scratch tile, dispatched on its physical width."
  (cond
    ((eq (getf p :kind) :tensor-map)
     (unless (eq *ad-runtime* :cuda)
       (error "VERIFY-AUTODIFF: kernel takes a CUtensorMap (TMA) implicit arg, which only the :cuda runtime can build; current runtime is ~A.  Pin the spec with VERIFY-AUTODIFF[CUDA]:." *ad-runtime*))
     (let* ((dname (getf p :describes))
            (d (find dname descs
                     :key (lambda (x) (getf x :name))
                     :test (lambda (a b) (and a b (string-equal a b))))))
       (unless d
         (error "VERIFY-AUTODIFF: CUtensorMap ~A describes input ~S, which is not among the directive's inputs (~{~A~^, ~})."
                (getf p :name) dname (mapcar (lambda (x) (getf x :name)) descs)))
       (multiple-value-bind (extents strides) (%vad-desc-extents-strides d)
         (cuda-bind-tensor-map-arg kernel (getf p :base) p
                                   (getf d :buffer) extents strides))))
    (t
     (case (getf p :arg-width)
       ;; 145 (P6): a 2-D local scratch tile is 9 args.  An MMA backward has
       ;; several (the forward's staged tiles, their _ADJ pairs, and the
       ;; backward's own transposed-operand staging).
       (9 (bind-local-scratch-matrix-arg
           kernel (getf p :base)
           (getf p :rows) (getf p :cols) (getf p :elem-bytes)))
       ;; BUG 084: :global scratch is a device allocation, not SLM.  The address space rides
       ;; on the metacrisp implicit-param record, so this is a lookup and not an inference.
       (6 (if (eq (getf p :address-space) :global)
              (bind-global-scratch-vector-arg
               kernel (getf p :base)
               (getf p :n-elements) (getf p :elem-bytes))
              (bind-local-scratch-vector-arg
               kernel (getf p :base)
               (getf p :n-elements) (getf p :elem-bytes))))
       (3 (if (eq (getf p :address-space) :global)
              (bind-global-scratch-cell-arg
               kernel (getf p :base) (getf p :elem-bytes))
              (bind-local-scratch-cell-arg
               kernel (getf p :base) (getf p :elem-bytes))))
       ;; Any other width is a rank-N tile (a RING is rank 3, width 12).  It
       ;; needs :dims; without them we cannot build the descriptor, and
       ;; guessing would under-bind exactly as the old catch-all did.
       (t (let ((dims (getf p :dims)))
            (unless dims
              (error "VERIFY-AUTODIFF: implicit param at slot ~D has arg-width ~D and no :dims, so its tensor record cannot be built.  Widths 3/6/9 are cell/vector/matrix; anything else needs :dims from the metacrisp :size-expr."
                     (getf p :base) (getf p :arg-width)))
            (bind-local-scratch-tensor-arg
             kernel (getf p :base) dims (getf p :elem-bytes))))))))

(defun %vad-output-length-for-input (desc)
  "Returns the buffer element count needed for a forward input buffer,
   or NIL when no buffer is needed (plain scalars / struct-by-value bound directly)."
  (case (getf desc :kind)
    (:scalar-float       1)
    (:vector-float       (getf desc :length))
    (:matrix-float       (getf desc :length))   ; rows*cols (145 P6)
    (:scalar-float-plain nil)   ; no forward buffer; bound on each launch
    (:scalar-int32-plain nil)   ; no forward buffer; bound on each launch
    (:scalar-ulong       nil)
    (:struct-by-value    nil)   ; no fwd buffer; bytes packed each launch
    (:soa-float          nil))) ; 223: a BYTE buffer of :footprint, allocated by VERIFY-AUTODIFF

(defun %vad-grad-bytes-for (desc)
  "Returns byte-size for the gradient buffer for input DESC."
  (case (getf desc :kind)
    (:scalar-float       4)                            ; cell of float
    (:scalar-float-plain 4)                            ; cell of float
    (:scalar-int32-plain 4)                            ; cell of float (int->float-grad)
    (:scalar-ulong       8)                            ; cell of double
    (:vector-float       (* 4 (getf desc :length)))    ; vector of float
    (:matrix-float       (* 4 (getf desc :length)))    ; matrix of float (145 P6)
    (:struct-by-value    (getf desc :grad-bytes))      ; shadow struct bytes
    (:soa-float          (getf desc :grad-footprint)))) ; 223: the S_ADJ soa-vector's footprint


(defun verify-autodiff (fwd-spv-path bwd-spv-path fwd-kernel-name
                       &key
                         (bwd-kernel-name (concatenate 'string fwd-kernel-name "_grad"))
                         inputs
                         at-points
                         structs
                         ;; Endeavour 223: soa-vector input names, and their layout plans
                         ;; (NAME -> (:fwd PLAN :bwd PLAN)) from %vad-read-soa-layouts.
                         soas
                         soa-layouts
                         ;; Endeavour 225 (BUG 202): by-value struct name -> its members
                         ;; ((NAME . TYPE) ...), from %vad-read-struct-members.
                         struct-members
                         ;; Endeavour 223: (NAME . N) when the output is a soa-vector.
                         output-soa
                         ;; Endeavour 223: :double when the output vector's elements are doubles.
                         output-elem
                         output-vec-length
                         ;; 145 (P6): (ROWS COLS) when the kernel's output is a 2-D
                         ;; matrix.  output-vec-length is set to ROWS*COLS alongside it,
                         ;; so every buffer-sized path (read-y, zero, seed) works
                         ;; unchanged; this only widens the ABI to 9 args and switches
                         ;; the binding.
                         output-mat-dims
                         ;; 145 (P6): threads per group.  1 = pre-145 behaviour.
                         (group-size 1)
                         ;; 145 (P8): number of workgroups.  >1 exercises the backward's
                         ;; cross-workgroup atomic gradient accumulation.
                         (group-count 1)
                         fwd-implicit-params
                         bwd-implicit-params
                         (seed-grad 1.0)
                         (h 1e-3)
                         (atol 1e-2)
                         verbose)
  "On-metal AD verification for a Crisp differentiable kernel.

   INPUTS is an alist (NAME-STRING . VALUE) in declaration order.  VALUE is:
     - a real number      -> scalar cell-of-float input (kernel takes 3 args)
     - an integer         -> scalar ulong input         (kernel takes 1 arg)
     - a list of reals    -> 1D contiguous-compact      (kernel takes 6 args)

   AT-POINTS is an alist (NAME-STRING . INDEX) giving the perturbation /
   comparison index for each vector input.

   Output is assumed to be a single (cell float) at the kernel boundary.

   For each PERTURBABLE input (scalar-float or vector-float-with-at):
     - Run forward at +h / -h perturbation -> central-difference FD.
   Then one backward run with all primals + seed-grad reads analytical
   gradients (scalar inputs: full cell; vector inputs: value at at-index).
   Per-input |analytical - numerical| is compared against ATOL.

   Returns (values PASS-P RESULTS).  RESULTS is a list of plists, one per
   perturbable input, in declaration order:
       (:name <string>
        :analytical <float>
        :numerical <float>
        :diff <float>)

   Phase 5b scope (endeavor 103): single (cell float) output; 1D compact
   vectors only.  Multi-dim tensors / records / structs are later phases."
  (flet ((vlog (control &rest args)
           (when verbose (apply #'format t control args))))
    (let* ((context nil) (queue nil)
           (fwd-program nil) (fwd-kernel nil)
           (bwd-program nil) (bwd-kernel nil)
           (descs nil) (output-fwd-base nil) (output-bwd-base nil)
           (grad-output-bwd-base nil)
           (output-buf nil) (output-grad-buf nil)
           (pass-p nil) (results nil)
           ;; Endeavour 223: a soa-vector output, or NIL.  Bound (dynamically) for the
           ;; whole run, so the output helpers and the descriptor widths see it.
           (*vad-output-soa* (and output-soa (%vad-output-soa-info output-soa soa-layouts)))
           ;; Endeavour 223: the output vector's elements are doubles (output-elem=double).
           (*vad-output-double* (eq output-elem :double)))
      (when (and *vad-output-double* (or output-mat-dims output-soa (null output-vec-length)))
        (error "VERIFY-AUTODIFF: output-elem=double is supported for a VECTOR output (output-vec=N) only."))
      (unwind-protect
          (progn
           (when (null inputs)
             (error "VERIFY-AUTODIFF: no inputs supplied"))

           ;; Sum implicit-param arg widths (default 6 per local-scratch
           ;; vector).  Both kernels can carry implicit params: the
           ;; forward kernel via user (let ((tile (make-scratch-vector
           ;; ...)))), the backward via AD-minted tile_ADJ shadows.
           (let ((fwd-prefix-args
                  (reduce #'+ fwd-implicit-params
                          :key (lambda (p) (getf p :arg-width 6))
                          :initial-value 0))
                 (bwd-prefix-args
                  (reduce #'+ bwd-implicit-params
                          :key (lambda (p) (getf p :arg-width 6))
                          :initial-value 0)))
             (multiple-value-setq (descs output-fwd-base output-bwd-base grad-output-bwd-base)
               (%vad-make-descriptors inputs at-points structs output-vec-length
                                      output-mat-dims
                                      :fwd-prefix-args fwd-prefix-args
                                      :bwd-prefix-args bwd-prefix-args
                                      :soas soas
                                      :soa-layouts soa-layouts
                                      :struct-members struct-members)))

           (multiple-value-bind (ctx q) (runtime-init)
             (setf context ctx
                   queue   q))

           (vlog "~&;   Loading kernels: ~a / ~a (~a input~:p)~%"
                 fwd-kernel-name bwd-kernel-name (length inputs))
           (let ((fwd-spv (read-spv-file fwd-spv-path))
                 (bwd-spv (read-spv-file bwd-spv-path)))
             (multiple-value-bind (p k) (create-program-and-kernel context fwd-spv fwd-kernel-name)
               (setf fwd-program p fwd-kernel k))
             (multiple-value-bind (p k) (create-program-and-kernel context bwd-spv bwd-kernel-name)
               (setf bwd-program p bwd-kernel k)))

           ;; --- Allocate input/grad buffers per descriptor.
           (dolist (d descs)
             (let ((n (%vad-output-length-for-input d)))
               (when n
                 (setf (getf d :buffer) (create-float-buffer context n))))
             ;; Endeavour 223: a soa-vector input is one byte buffer of its footprint.
             (when (eq (getf d :kind) :soa-float)
               (setf (getf d :buffer)
                     (runtime-create-grad-buffer context (getf d :footprint))))
             ;; Grad buffer is always a single allocation; its byte-size depends
             ;; on kind (4 for float-cell, 8 for double-cell, 4*len for vector).
             (setf (getf d :grad-buffer)
                   (runtime-create-grad-buffer context (%vad-grad-bytes-for d))))
           ;; Output buffer: 1 element for scalar-cell output, N for vector.
           ;; Grad output (seed) buffer: same shape as output.
           ;; Endeavour 223: a soa-vector output is a byte buffer of its footprint, its seed
           ;; one of the S_ADJ footprint.
           (setf output-buf
                 (cond (*vad-output-soa*
                        (runtime-create-grad-buffer context (getf *vad-output-soa* :footprint)))
                       ((and output-vec-length *vad-output-double*)   ; 223
                        (runtime-create-grad-buffer context (* 8 output-vec-length)))
                       (output-vec-length (create-float-buffer context output-vec-length))
                       (t (create-float-cell-buffer context)))
                 output-grad-buf
                 (cond (*vad-output-soa*
                        (runtime-create-grad-buffer context (getf *vad-output-soa* :grad-footprint)))
                       ((and output-vec-length *vad-output-double*)   ; 223
                        (runtime-create-grad-buffer context (* 8 output-vec-length)))
                       (output-vec-length (create-float-buffer context output-vec-length))
                       (t (create-float-cell-buffer context))))

           (labels
               ((arg-base-for (d kernel)
                  "Picks DESC's arg-base based on which kernel we're binding to.
                   For the backward kernel this includes the implicit-param
                   prefix offset already baked into :bwd-arg-base."
                  (cond
                   ((eq kernel fwd-kernel) (getf d :fwd-arg-base))
                   ((eq kernel bwd-kernel) (getf d :bwd-arg-base))
                   (t (error "arg-base-for: unknown kernel handle ~A" kernel))))
                (apply-primals (kernel perturb-desc delta &optional perturb-field)
                  "Stages every input for the next launch of KERNEL.
                   When PERTURB-DESC is non-NIL, perturbs that input by DELTA.
                   PERTURB-FIELD names the specific :struct-by-value field to
                   perturb (the field-name string, e.g. \"P.x\"); ignored for
                   non-struct inputs."
                  (dolist (d descs)
                    (case (getf d :kind)
                      (:scalar-float
                       (let* ((v (cl:float (getf d :value) 1.0))
                              (vv (if (eq d perturb-desc)
                                      (cl:float (+ v delta) 1.0) v)))
                         (write-float-cell queue (getf d :buffer) vv)))
                      (:scalar-float-plain
                       (let* ((v (cl:float (getf d :value) 1.0))
                              (vv (if (eq d perturb-desc)
                                      (cl:float (+ v delta) 1.0) v)))
                         (bind-float-scalar-arg kernel (arg-base-for d kernel) vv)))
                      (:scalar-int32-plain
                       (bind-int32-scalar-arg kernel (arg-base-for d kernel) (getf d :value)))
                      (:scalar-ulong
                       (bind-uint64-scalar-arg kernel (arg-base-for d kernel) (getf d :value)))
                      ;; 145 (P6): matrices share this path — :perturb-i is a FLAT index
                      ;; and the device buffer is flat row-major.
                      ((:vector-float :matrix-float)
                       (let* ((vals (%vad-flatten-values (getf d :value)))
                              (i    (getf d :perturb-i))
                              (perturbed
                               (if (eq d perturb-desc)
                                   (loop for v in vals
                                         for k from 0
                                         collect (if (eql k i)
                                                     (+ (cl:float v 1.0) delta)
                                                     v))
                                   vals)))
                         (%vad-write-input-vector queue d perturbed)))
                      (:struct-by-value
                       (let* ((fields-raw (getf d :fields))
                              (perturbed-fields
                               (if (and (eq d perturb-desc) perturb-field)
                                   (loop for f in fields-raw
                                         collect (if (string= (getf f :name) perturb-field)
                                                     (let ((f2 (copy-list f)))
                                                       (setf (getf f2 :value)
                                                             (+ (cl:float (getf f :value) 1.0) delta))
                                                       f2)
                                                     f))
                                   fields-raw)))
                         (bind-struct-by-value-arg kernel (arg-base-for d kernel)
                                                   perturbed-fields
                                                   (getf d :total-bytes))))
                      ;; Endeavour 223: rewrite the whole soa image; PERTURB-FIELD names the
                      ;; member ("sv.x") whose element :perturb-i moves by DELTA.
                      (:soa-float
                       (%vad-soa-write
                        queue (getf d :buffer) (getf d :plan) (getf d :length) (getf d :footprint)
                        (loop for m in (getf d :members)
                              collect (if (and (eq d perturb-desc) perturb-field
                                               (string= (getf m :name) perturb-field))
                                          (loop for v in (getf m :value)
                                                for k from 0
                                                collect (if (eql k (getf d :perturb-i))
                                                            (+ (cl:float v 1.0) delta)
                                                            v))
                                          (getf m :value))))))))
                (bind-static-input-args (kernel)
                  "Binds the inputs that have a persistent backing buffer
                   (cells and vectors).  Plain floats, ulongs, and structs
                   are bound on every iteration by APPLY-PRIMALS."
                  (dolist (d descs)
                    (let ((base (arg-base-for d kernel)))
                      (case (getf d :kind)
                        (:scalar-float (bind-cell-arg kernel base (getf d :buffer)))
                        (:vector-float (bind-vector-arg kernel base (getf d :buffer) (getf d :length)))
                        ;; 145 (P6)
                        (:matrix-float (bind-matrix-arg kernel base (getf d :buffer)
                                                        (getf d :rows) (getf d :cols)))
                        ;; Endeavour 223
                        (:soa-float (%vad-soa-bind kernel base (getf d :buffer)
                                                   (getf d :footprint) (getf d :length)
                                                   (getf d :aos)))))))
                (bind-grad-args ()
                  (dolist (d descs)
                    (let ((base (getf d :grad-arg-base)))
                      (case (getf d :kind)
                        ((:scalar-float :scalar-float-plain :scalar-int32-plain)
                         (bind-cell-arg bwd-kernel base (getf d :grad-buffer)))
                        (:scalar-ulong
                         (bind-cell-arg bwd-kernel base (getf d :grad-buffer)
                                        :byte-size 8))
                        (:vector-float
                         (bind-vector-arg bwd-kernel base (getf d :grad-buffer)
                                          (getf d :length)))
                        ;; 145 (P6)
                        (:matrix-float
                         (bind-matrix-arg bwd-kernel base (getf d :grad-buffer)
                                          (getf d :rows) (getf d :cols)))
                        (:struct-by-value
                         ;; Shadow grad cell: cell-of-shadow-struct (byte_size = sum
                         ;; of shadow-promoted field sizes, 4 per field for phase B).
                         (bind-cell-arg bwd-kernel base (getf d :grad-buffer)
                                        :byte-size (getf d :grad-bytes)))
                        ;; Endeavour 223: the S_ADJ soa-vector, its own layout.
                        (:soa-float
                         (%vad-soa-bind bwd-kernel base (getf d :grad-buffer)
                                        (getf d :grad-footprint) (getf d :length)
                                        (getf d :aos)))))))
                (zero-grads ()
                  (dolist (d descs)
                    (case (getf d :kind)
                      ((:scalar-float :scalar-float-plain :scalar-int32-plain)
                       (write-float-cell queue (getf d :grad-buffer) 0.0))
                      ((:vector-float :matrix-float)   ; 145 (P6)
                       (write-float-vector queue (getf d :grad-buffer)
                                           (make-list (getf d :length)
                                                      :initial-element 0.0)))
                      (:scalar-ulong
                       (cffi:with-foreign-object (data :uint64 1)
                         (setf (cffi:mem-aref data :uint64 0) 0)
                         (write-bytes-to-buffer queue (getf d :grad-buffer) data 8)))
                      (:struct-by-value
                       (let ((nbytes (getf d :grad-bytes)))
                         (cffi:with-foreign-object (data :uint8 nbytes)
                           (loop for i from 0 below nbytes
                                 do (setf (cffi:mem-aref data :uint8 i) 0))
                           (write-bytes-to-buffer queue (getf d :grad-buffer) data nbytes))))
                      ;; Endeavour 223
                      (:soa-float
                       (%vad-zero-bytes queue (getf d :grad-buffer) (getf d :grad-footprint)))))))

             ;; Bind any forward-kernel implicit-params (local-mem scratch
             ;; vectors declared via make-scratch-vector inside the kernel).
             ;; Must precede static input binds so the declared input slots
             ;; line up.
             (dolist (p fwd-implicit-params)
               (%vad-bind-implicit-param fwd-kernel p descs))
             ;; Static binds: buffer-backed inputs bound once.
             (bind-static-input-args fwd-kernel)
             (cond
               (*vad-output-soa*                                  ; endeavour 223
                (%vad-soa-bind fwd-kernel output-fwd-base output-buf
                               (getf *vad-output-soa* :footprint) (getf *vad-output-soa* :n)
                               (getf *vad-output-soa* :aos)))
               (output-mat-dims                                   ; 145 (P6)
                (bind-matrix-arg fwd-kernel output-fwd-base output-buf
                                 (first output-mat-dims) (second output-mat-dims)))
               ((and output-vec-length *vad-output-double*)       ; 223
                (%vad-bind-double-vector fwd-kernel output-fwd-base output-buf output-vec-length))
               (output-vec-length
                (bind-vector-arg fwd-kernel output-fwd-base output-buf output-vec-length))
               (t (bind-cell-arg fwd-kernel output-fwd-base output-buf)))
             ;; Backward-kernel implicit-params: the original scratch tiles
             ;; PLUS any AD-minted tile_ADJ shadows.
             (dolist (p bwd-implicit-params)
               (%vad-bind-implicit-param bwd-kernel p descs))
             (bind-static-input-args bwd-kernel)
             (cond
              (*vad-output-soa*                                   ; endeavour 223
               (%vad-soa-bind bwd-kernel output-bwd-base output-buf
                              (getf *vad-output-soa* :footprint) (getf *vad-output-soa* :n)
                              (getf *vad-output-soa* :aos))
               (%vad-soa-bind bwd-kernel grad-output-bwd-base output-grad-buf
                              (getf *vad-output-soa* :grad-footprint) (getf *vad-output-soa* :n)
                              (getf *vad-output-soa* :aos)))
              (t
             (if output-vec-length
                 (progn
                   (if output-mat-dims                            ; 145 (P6)
                       (progn
                         (bind-matrix-arg bwd-kernel output-bwd-base output-buf
                                          (first output-mat-dims) (second output-mat-dims))
                         (bind-matrix-arg bwd-kernel grad-output-bwd-base output-grad-buf
                                          (first output-mat-dims) (second output-mat-dims)))
                       (if *vad-output-double*                    ; 223
                           (progn
                             (%vad-bind-double-vector bwd-kernel output-bwd-base      output-buf      output-vec-length)
                             (%vad-bind-double-vector bwd-kernel grad-output-bwd-base output-grad-buf output-vec-length))
                           (progn
                             (bind-vector-arg bwd-kernel output-bwd-base       output-buf      output-vec-length)
                             (bind-vector-arg bwd-kernel grad-output-bwd-base  output-grad-buf output-vec-length)))))
                 (progn
                   (bind-cell-arg bwd-kernel output-bwd-base       output-buf)
                   (bind-cell-arg bwd-kernel grad-output-bwd-base  output-grad-buf)))))
             (bind-grad-args)

             ;; --- Forward at unperturbed primals, capture Y.
             ;; Y is scalar for cell output, sum-of-elements for vector output.
             ;; The vector case treats f(A) = sum_i C[i] = dot(C, all-ones-seed);
             ;; df/dA[k] = sum_i (dC[i]/dA[k]) which is exactly the per-element
             ;; gradient summed across the output vector — the same value that
             ;; AD writes into A_grad[k].
             (apply-primals fwd-kernel nil 0.0)
             (if (and output-vec-length (not *vad-output-double*))   ; 223: a double output zeroes via the helper
                 (write-float-vector queue output-buf
                                     (make-list output-vec-length :initial-element 0.0))
                 (%vad-zero-output queue output-buf output-vec-length))
             (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
             (let ((y-at-primals (%vad-read-y queue output-buf output-vec-length)))
               (vlog "~&;   y(primals) = ~a~%" y-at-primals)

               ;; --- Per-input central-difference FD --------------------
               (let ((fd-rows nil))
                 (dolist (d descs)
                   (case (getf d :kind)
                     (:scalar-ulong nil) ; skip
                     (:scalar-int32-plain
                      ;; Int has no continuous derivative.  Mark numerical as
                      ;; :skipped so the FD-vs-analytical comparison ignores
                      ;; this field.  Authors should use expect.<name>=<value>
                      ;; in the directive to verify the analytical grad
                      ;; against whatever the AD machinery's known result is
                      ;; (e.g. 0.0 for record-at-boundary int fields; the
                      ;; chain-rule value for struct-at-boundary int fields
                      ;; via the shadow-struct mechanism).
                      (push (cons (getf d :name) :skipped) fd-rows)
                      (vlog "~&;   d/d~a: skipped (int — no FD comparison)~%"
                            (getf d :name)))
                     ((:scalar-float :scalar-float-plain)
                      (apply-primals fwd-kernel d h)
                      (%vad-zero-output queue output-buf output-vec-length)
                      (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                      (let ((y-plus (%vad-read-y queue output-buf output-vec-length)))
                        (apply-primals fwd-kernel d (- h))
                        (%vad-zero-output queue output-buf output-vec-length)
                        (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                        (let* ((y-minus (%vad-read-y queue output-buf output-vec-length))
                               (grad (/ (- y-plus y-minus) (* 2.0 h))))
                          (push (cons (getf d :name) grad) fd-rows)
                          (vlog "~&;   d/d~a: y+=~a y-=~a num=~a~%"
                                (getf d :name) y-plus y-minus grad))))
                     ((:vector-float :matrix-float)     ; 145 (P6)
                      (let ((at (getf d :perturb-i)))
                        (when at
                          (apply-primals fwd-kernel d h)
                          (%vad-zero-output queue output-buf output-vec-length)
                          (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                          (let ((y-plus (%vad-read-y queue output-buf output-vec-length)))
                            (apply-primals fwd-kernel d (- h))
                            (%vad-zero-output queue output-buf output-vec-length)
                            (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                            (let* ((y-minus (%vad-read-y queue output-buf output-vec-length))
                                   (grad (/ (- y-plus y-minus) (* 2.0 h))))
                              (push (cons (getf d :name) grad) fd-rows)
                              (vlog "~&;   d/d~a[~a]: y+=~a y-=~a num=~a~%"
                                    (getf d :name) at y-plus y-minus grad))))))
                     (:struct-by-value
                      ;; FD per float field; int fields mark numerical as
                      ;; :skipped (see :scalar-int32-plain comment above).
                      (dolist (f (getf d :fields))
                        (let ((fname (getf f :name)))
                          (case (getf f :ftype)
                            (:int32
                             (push (cons fname :skipped) fd-rows)
                             (vlog "~&;   d/d~a: skipped (int field — no FD comparison)~%" fname))
                            ;; 225 (BUG 202): a 16-bit field is perturbed like a float one
                            ;; (its packing encodes it); the spec's h= must be exact in it.
                            ((:float :half :bfloat16)
                             (apply-primals fwd-kernel d h fname)
                             (%vad-zero-output queue output-buf output-vec-length)
                             (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                             (let ((y-plus (%vad-read-y queue output-buf output-vec-length)))
                               (apply-primals fwd-kernel d (- h) fname)
                               (%vad-zero-output queue output-buf output-vec-length)
                               (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                               (let* ((y-minus (%vad-read-y queue output-buf output-vec-length))
                                      (grad (/ (- y-plus y-minus) (* 2.0 h))))
                                 (push (cons fname grad) fd-rows)
                                 (vlog "~&;   d/d~a (struct field): y+=~a y-=~a num=~a~%"
                                       fname y-plus y-minus grad))))))))
                     ;; Endeavour 223: FD per member at element :perturb-i; an integer
                     ;; member has no FD (as for a struct's int field) -- expect.<name> checks it.
                     (:soa-float
                      (let ((at (getf d :perturb-i)))
                        (when at
                          (loop for m in (getf d :members)
                                for p in (getf d :plan)
                                for mname = (getf m :name)
                                do (if (not (%vad-soa-real-member-p p))
                                       (progn
                                         (push (cons mname :skipped) fd-rows)
                                         (vlog "~&;   d/d~a: skipped (int member -- no FD comparison)~%" mname))
                                       (progn
                                         (apply-primals fwd-kernel d h mname)
                                         (%vad-zero-output queue output-buf output-vec-length)
                                         (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                                         (let ((y-plus (%vad-read-y queue output-buf output-vec-length)))
                                           (apply-primals fwd-kernel d (- h) mname)
                                           (%vad-zero-output queue output-buf output-vec-length)
                                           (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count)
                                           (let* ((y-minus (%vad-read-y queue output-buf output-vec-length))
                                                  (grad (/ (- y-plus y-minus) (* 2.0 h))))
                                             (push (cons mname grad) fd-rows)
                                             (vlog "~&;   d/d~a[~a] (soa member): y+=~a y-=~a num=~a~%"
                                                   mname at y-plus y-minus grad)))))))))))

                 ;; --- Backward with primals + seed.
                 ;; The FD loop's last forward perturbation left output-buf in
                 ;; a perturbed state.  For cell outputs we restore y-at-primals
                 ;; directly; for vector outputs we re-run the unperturbed
                 ;; forward to repopulate the buffer with the correct per-element
                 ;; primals (we never saved the vector, only its scalar sum).
                 (apply-primals bwd-kernel nil 0.0)
                 (if (or output-vec-length *vad-output-soa*)   ; 223: re-run, as for a vector
                     (progn
                       (apply-primals fwd-kernel nil 0.0)
                       (%vad-zero-output queue output-buf output-vec-length)
                       (launch-kernel-1d queue fwd-kernel :group-size group-size :global-size group-count))
                     (write-float-cell queue output-buf y-at-primals))
                 (%vad-seed-grad-output queue output-grad-buf output-vec-length
                                        (cl:float seed-grad 1.0))
                 (zero-grads)
                 (launch-kernel-1d queue bwd-kernel :group-size group-size :global-size group-count)

                 ;; --- Read analytical grads per perturbable input.
                 (let ((ana-rows nil))
                   (dolist (d descs)
                     (case (getf d :kind)
                       (:scalar-ulong nil)
                       ((:scalar-float :scalar-float-plain :scalar-int32-plain)
                        (push (cons (getf d :name)
                                    (read-float-cell queue (getf d :grad-buffer)))
                              ana-rows))
                       ((:vector-float :matrix-float)   ; 145 (P6)
                        (let ((at (getf d :perturb-i)))
                          (when at
                            (push (cons (getf d :name)
                                        (read-float-vector-elem queue
                                                                (getf d :grad-buffer)
                                                                at))
                                  ana-rows))))
                       (:struct-by-value
                        ;; Read N floats from the shadow grad cell, in field
                        ;; declaration order (offsets 0, 4, 8, ...).
                        (let ((nbytes (getf d :grad-bytes)))
                          (cffi:with-foreign-object (raw :uint8 nbytes)
                            (read-bytes-from-buffer queue (getf d :grad-buffer) raw nbytes)
                            (format *error-output* "~&[DBG] struct ~A grad raw bytes:" (getf d :name))
                            (loop for i from 0 below nbytes
                                  do (format *error-output* " ~2,'0X" (cffi:mem-aref raw :uint8 i)))
                            (format *error-output* "~%")))
                        ;; 225 (BUG 202): by the member's place in the all-float shadow struct
                        ;; (:grad-offset, from %vad-finalize-struct-desc) when the layout is known;
                        ;; else the directive order, as before.
                        (loop for f in (getf d :fields)
                              for i from 0
                              do (push (cons (getf f :name)
                                             (read-float-vector-elem queue
                                                                     (getf d :grad-buffer)
                                                                     (if (getf f :grad-offset)
                                                                         (floor (getf f :grad-offset) 4)
                                                                         i)))
                                       ana-rows)))
                       ;; Endeavour 223: member m's gradient at element :perturb-i, from the
                       ;; S_ADJ soa-vector's layout -- a float or a double (checked by
                       ;; %vad-finalize-soa-desc), read at its own size.
                       (:soa-float
                        (let ((at (getf d :perturb-i)))
                          (when at
                            (loop for m in (getf d :members)
                                  for gp in (getf d :grad-plan)
                                  for gstart in (getf d :grad-starts)
                                  do (push (cons (getf m :name)
                                                 (%vad-read-real-at queue (getf d :grad-buffer)
                                                                    (+ gstart (* at (or (getf gp :step) (getf gp :size))))
                                                                    (%vad-soa-store-type gp)))
                                           ana-rows)))))))

                   (setf fd-rows  (nreverse fd-rows)
                         ana-rows (nreverse ana-rows))
                   ;; Build per-field results.  When FD was skipped (int
                   ;; fields), :numerical and :diff are :skipped and pass-p
                   ;; ignores those entries; expect.<name> still verifies
                   ;; :analytical against the directive's value.
                   (setf results
                         (loop for (name . num) in fd-rows
                               for ana = (cdr (assoc name ana-rows :test #'string=))
                               collect (list :name name
                                             :analytical ana
                                             :numerical num
                                             :diff (if (eq num :skipped)
                                                       :skipped
                                                       (abs (- ana num))))))
                   (setf pass-p (every (lambda (r)
                                         (or (eq (getf r :diff) :skipped)
                                             (< (getf r :diff) atol)))
                                       results))
                   (vlog "~&;   pass-p = ~a~%" pass-p))))))

        ;; Cleanup
        (when output-buf      (runtime-release-buffer context output-buf))
        (when output-grad-buf (runtime-release-buffer context output-grad-buf))
        (dolist (d descs)
          (when (getf d :buffer)      (runtime-release-buffer context (getf d :buffer)))
          (when (getf d :grad-buffer) (runtime-release-buffer context (getf d :grad-buffer))))
        (when fwd-kernel  (runtime-release-kernel fwd-kernel))
        (when fwd-program (runtime-release-program fwd-program))
        (when bwd-kernel  (runtime-release-kernel bwd-kernel))
        (when bwd-program (runtime-release-program bwd-program))
        (runtime-shutdown context queue))

      (values pass-p results))))


;;; ======================================================================
;;; === Level Zero helpers (parallel to the opencl-* layer above) ========
;;; ======================================================================
;;;
;;; Each l0-* helper has the same arity and same logical role as the
;;; matching opencl-* helper, so the dispatch shim below can pick between
;;; them on (*ad-runtime*) without the caller (or VERIFY-AUTODIFF body)
;;; knowing which runtime is in play.
;;;
;;; Two adapter notes:
;;;
;;;   1. The "queue" arg the OpenCL helpers take is ignored under L0:
;;;      USM-shared allocations are host-addressable, so read/write are
;;;      just (setf (cffi:mem-ref ...)).  And dispatch creates a fresh
;;;      command queue + list per launch (cheap and stateless; can be
;;;      pooled later if it shows up in profiling).
;;;
;;;   2. The L0 device handle is held in *AD-DEVICE* (a dynamic var),
;;;      set by RUNTIME-INIT before any L0 helper runs.  Helpers that
;;;      need the device read it from there instead of taking it as
;;;      an extra arg, preserving the OpenCL-helper signatures.

(defun l0-make-zeroed-struct (struct-name)
  "Allocate a foreign struct sized for STRUCT-NAME and zero-fill it.
   Caller must (cffi:foreign-free) the returned pointer."
  (let* ((n (cffi:foreign-type-size (list :struct struct-name)))
         (p (cffi:foreign-alloc :uchar :count n)))
    (loop for i from 0 below n do (setf (cffi:mem-aref p :uchar i) 0))
    p))

(defun l0-create-program-and-kernel (context spv-data kernel-name)
  "L0 counterpart of OPENCL-CREATE-PROGRAM-AND-KERNEL.  CONTEXT is the
   L0 ze_context_handle_t.  Reads device from *AD-DEVICE*.  Returns
   (values module kernel) where MODULE plays the role OpenCL's program
   plays (release with ZE-MODULE-DESTROY)."
  (let* ((il-len (length spv-data))
         (il-ptr (cffi:foreign-alloc :uchar :count il-len))
         (desc   (l0-make-zeroed-struct 'ze-module-desc))
         (kdesc  (l0-make-zeroed-struct 'ze-kernel-desc))
         (name-bytes (length kernel-name))
         (name-c (cffi:foreign-alloc :char :count (1+ name-bytes))))
    (unwind-protect
        (progn
         (loop for i from 0 below il-len
               do (setf (cffi:mem-aref il-ptr :uchar i) (aref spv-data i)))
         (setf (cffi:foreign-slot-value desc '(:struct ze-module-desc) 'stype)
               +ZE-STYPE-MODULE-DESC+
               (cffi:foreign-slot-value desc '(:struct ze-module-desc) 'format)
               +ZE-MODULE-FORMAT-IL-SPIRV+
               (cffi:foreign-slot-value desc '(:struct ze-module-desc) 'input-size)
               il-len
               (cffi:foreign-slot-value desc '(:struct ze-module-desc) 'p-input-module)
               il-ptr)
         (cffi:with-foreign-objects ((mod-out :pointer) (log-out :pointer))
           (setf (cffi:mem-ref log-out :pointer) (cffi:null-pointer))
           (let ((err (ze-module-create context *ad-device* desc mod-out log-out)))
             (unless (= err +ZE-RESULT-SUCCESS+)
               (let ((blog (ze-fetch-build-log (cffi:mem-ref log-out :pointer))))
                 (error "L0 zeModuleCreate(~a) failed: 0x~X~@[~%  build log:~%~A~]"
                        kernel-name err blog)))
             (let ((module (cffi:mem-ref mod-out :pointer))
                   (log    (cffi:mem-ref log-out :pointer)))
               (unless (cffi:null-pointer-p log)
                 (ze-module-build-log-destroy log))
               (loop for i from 0 below name-bytes
                     do (setf (cffi:mem-aref name-c :char i)
                              (char-code (char kernel-name i))))
               (setf (cffi:mem-aref name-c :char name-bytes) 0)
               (setf (cffi:foreign-slot-value kdesc '(:struct ze-kernel-desc) 'stype)
                     +ZE-STYPE-KERNEL-DESC+
                     (cffi:foreign-slot-value kdesc '(:struct ze-kernel-desc) 'p-kernel-name)
                     name-c)
               (cffi:with-foreign-object (kern-out :pointer)
                 (check-ze (ze-kernel-create module kdesc kern-out))
                 (values module (cffi:mem-ref kern-out :pointer)))))))
      (cffi:foreign-free il-ptr)
      (cffi:foreign-free desc)
      (cffi:foreign-free kdesc)
      (cffi:foreign-free name-c))))

(defun l0-alloc-shared (context bytes alignment)
  "Allocate a USM-shared buffer of BYTES with ALIGNMENT.  Returns the
   host-addressable pointer."
  (let ((dev-desc (l0-make-zeroed-struct 'ze-device-mem-alloc-desc))
        (hst-desc (l0-make-zeroed-struct 'ze-host-mem-alloc-desc)))
    (unwind-protect
        (progn
         (setf (cffi:foreign-slot-value dev-desc '(:struct ze-device-mem-alloc-desc) 'stype)
               +ZE-STYPE-DEVICE-MEM-ALLOC-DESC+
               (cffi:foreign-slot-value hst-desc '(:struct ze-host-mem-alloc-desc) 'stype)
               +ZE-STYPE-HOST-MEM-ALLOC-DESC+)
         (cffi:with-foreign-object (pp :pointer)
           (check-ze (ze-mem-alloc-shared context dev-desc hst-desc bytes alignment
                                          *ad-device* pp))
           (cffi:mem-ref pp :pointer)))
      (cffi:foreign-free dev-desc)
      (cffi:foreign-free hst-desc))))

(defun l0-create-float-cell-buffer (context)
  (l0-alloc-shared context 4 4))

(defun l0-write-float-cell (queue buffer value)
  (declare (ignore queue))
  (setf (cffi:mem-ref buffer :float) (cl:float value 1.0)))

(defun l0-read-float-cell (queue buffer)
  (declare (ignore queue))
  (cffi:mem-ref buffer :float))

(defun l0-create-float-buffer (context n-elements)
  (l0-alloc-shared context (* 4 n-elements) 4))

(defun l0-write-float-vector (queue buffer values)
  (declare (ignore queue))
  (loop for v in values
        for i from 0
        do (setf (cffi:mem-aref buffer :float i) (cl:float v 1.0))))

(defun l0-opencl-read-float-vector (queue buffer n)
  (declare (ignore queue))
  (loop for i from 0 below n
        collect (cffi:mem-aref buffer :float i)))

(defun l0-opencl-read-float-vector-elem (queue buffer i)
  (declare (ignore queue))
  (cffi:mem-aref buffer :float i))

(defun l0-bind-cell-arg (kernel base-index buffer &key (byte-size 4) (offset 0))
  "L0 cell binding: 3 args at BASE-INDEX, BASE+1, BASE+2."
  (cffi:with-foreign-objects ((p-ptr :pointer) (p-bs :uint64) (p-off :uint64))
    (setf (cffi:mem-ref p-ptr :pointer) buffer
          (cffi:mem-ref p-bs :uint64) byte-size
          (cffi:mem-ref p-off :uint64) offset)
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                            (cffi:foreign-type-size :pointer) p-ptr))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 1)
                                            (cffi:foreign-type-size :uint64) p-bs))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 2)
                                            (cffi:foreign-type-size :uint64) p-off))))

(defun l0-bind-vector-arg (kernel base-index buffer length)
  "L0 1D-vector binding: 6 args (ptr, parent-byte_size, offset, stride[0],
   extent[0], length).  Mirrors OPENCL-BIND-VECTOR-ARG exactly."
  (cffi:with-foreign-objects ((p-ptr :pointer)
                              (p-bs :uint64) (p-off :uint64)
                              (p-stride :uint64) (p-extent :uint64) (p-len :uint64))
    (setf (cffi:mem-ref p-ptr :pointer) buffer
          (cffi:mem-ref p-bs :uint64) (* 4 length)
          (cffi:mem-ref p-off :uint64) 0
          (cffi:mem-ref p-stride :uint64) 1
          (cffi:mem-ref p-extent :uint64) length
          (cffi:mem-ref p-len :uint64) length)
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                            (cffi:foreign-type-size :pointer) p-ptr))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 1)
                                            (cffi:foreign-type-size :uint64) p-bs))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 2)
                                            (cffi:foreign-type-size :uint64) p-off))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 3)
                                            (cffi:foreign-type-size :uint64) p-stride))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 4)
                                            (cffi:foreign-type-size :uint64) p-extent))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 5)
                                            (cffi:foreign-type-size :uint64) p-len))))

(defun l0-bind-matrix-arg (kernel base-index buffer rows cols)
  "L0 2-D matrix binding: 9 args.  Mirrors OPENCL-BIND-MATRIX-ARG exactly."
  (cffi:with-foreign-objects ((a0 :pointer) (a1 :uint64) (a2 :uint64) (a3 :uint64)
                              (a4 :uint64) (a5 :uint64) (a6 :uint64) (a7 :uint64)
                              (a8 :uint64))
    (setf (cffi:mem-ref a0 :pointer) buffer
          (cffi:mem-ref a1 :uint64) (* 4 rows cols)
          (cffi:mem-ref a2 :uint64) 0
          (cffi:mem-ref a3 :uint64) 0
          (cffi:mem-ref a4 :uint64) cols
          (cffi:mem-ref a5 :uint64) 1
          (cffi:mem-ref a6 :uint64) rows
          (cffi:mem-ref a7 :uint64) cols
          (cffi:mem-ref a8 :uint64) (* rows cols))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                            (cffi:foreign-type-size :pointer) a0))
    (loop for k from 1 below 9
          for obj in (list a1 a2 a3 a4 a5 a6 a7 a8)
          do (check-ze (ze-kernel-set-argument-value kernel (+ base-index k)
                                                     (cffi:foreign-type-size :uint64) obj)))))

(defun l0-bind-uint64-scalar-arg (kernel arg-index value)
  (cffi:with-foreign-object (p :uint64)
    (setf (cffi:mem-ref p :uint64) value)
    (check-ze (ze-kernel-set-argument-value kernel arg-index
                                            (cffi:foreign-type-size :uint64) p))))

(defun l0-bind-float-scalar-arg (kernel arg-index value)
  (cffi:with-foreign-object (p :float)
    (setf (cffi:mem-ref p :float) (cl:float value 1.0))
    (check-ze (ze-kernel-set-argument-value kernel arg-index
                                            (cffi:foreign-type-size :float) p))))

(defun l0-bind-int32-scalar-arg (kernel arg-index value)
  (cffi:with-foreign-object (p :int32)
    (setf (cffi:mem-ref p :int32) value)
    (check-ze (ze-kernel-set-argument-value kernel arg-index
                                            (cffi:foreign-type-size :int32) p))))

(defun l0-bind-struct-by-value-arg (kernel arg-index fields total-bytes)
  (cffi:with-foreign-object (data :uint8 total-bytes)
    (loop for i from 0 below total-bytes
          do (setf (cffi:mem-aref data :uint8 i) 0))
    (dolist (f fields)
      (let ((offset (getf f :offset))
            (ftype  (getf f :ftype))
            (value  (getf f :value)))
        (case ftype
          (:float (setf (cffi:mem-ref (cffi:inc-pointer data offset) :float)
                        (cl:float value 1.0)))
          (:int32 (setf (cffi:mem-ref (cffi:inc-pointer data offset) :int32) value))
          ((:half :bfloat16) (%vad-pack-16bit data offset ftype value))   ; 225 (BUG 202)
          (t (error "l0-bind-struct-by-value-arg: unsupported ftype ~A" ftype)))))
    (check-ze (ze-kernel-set-argument-value kernel arg-index total-bytes data))))

(defun l0-opencl-launch-kernel-1d (queue kernel &key (global-size 1) (group-size 1))
  "L0 launch: sets group size to (1,1,1), launches with (GLOBAL-SIZE,1,1)
   groups.  Creates a fresh command queue + list per call (cheap; pool
   later if needed)."
  (declare (ignore queue))
  (let ((context nil))
    ;; We need the context for queue/list creation.  *ad-context* is bound
    ;; by RUNTIME-INIT.
    (setf context *ad-context*)
    ;; 145 (P6): GROUP-SIZE threads per group.  Default 1 (pre-145 behaviour); an MMA
    ;; kernel needs its full sub-group or the cooperative ops do nothing at all.
    (check-ze (ze-kernel-set-group-size kernel group-size 1 1))
    (cffi:with-foreign-objects ((gc '(:struct ze-group-count))
                                (cl-desc '(:struct ze-command-list-desc))
                                (cq-desc '(:struct ze-command-queue-desc))
                                (cl-out :pointer)
                                (cq-out :pointer)
                                (cl-arr :pointer))
      (setf (cffi:foreign-slot-value gc '(:struct ze-group-count) 'x) global-size
            (cffi:foreign-slot-value gc '(:struct ze-group-count) 'y) 1
            (cffi:foreign-slot-value gc '(:struct ze-group-count) 'z) 1)
      (loop for i from 0 below (cffi:foreign-type-size '(:struct ze-command-list-desc))
            do (setf (cffi:mem-aref cl-desc :uchar i) 0))
      (loop for i from 0 below (cffi:foreign-type-size '(:struct ze-command-queue-desc))
            do (setf (cffi:mem-aref cq-desc :uchar i) 0))
      (setf (cffi:foreign-slot-value cl-desc '(:struct ze-command-list-desc) 'stype)
            +ZE-STYPE-COMMAND-LIST-DESC+
            (cffi:foreign-slot-value cq-desc '(:struct ze-command-queue-desc) 'stype)
            +ZE-STYPE-COMMAND-QUEUE-DESC+)
      (check-ze (ze-command-list-create context *ad-device* cl-desc cl-out))
      (check-ze (ze-command-queue-create context *ad-device* cq-desc cq-out))
      (let ((cl-h (cffi:mem-ref cl-out :pointer))
            (cq-h (cffi:mem-ref cq-out :pointer)))
        (unwind-protect
            (progn
             (check-ze (ze-command-list-append-launch-kernel
                        cl-h kernel gc (cffi:null-pointer) 0 (cffi:null-pointer)))
             (check-ze (ze-command-list-close cl-h))
             (setf (cffi:mem-ref cl-arr :pointer) cl-h)
             (check-ze (ze-command-queue-execute-command-lists
                        cq-h 1 cl-arr (cffi:null-pointer)))
             (check-ze (ze-command-queue-synchronize cq-h +ZE-UINT64-MAX+)))
          (ze-command-list-destroy cl-h)
          (ze-command-queue-destroy cq-h))))))


;;; ======================================================================
;;; === CUDA helpers (parallel to the opencl-* / l0-* layers above) ======
;;; ======================================================================
;;;
;;; Endeavor 147.  Each cuda-* helper has the same arity and logical role
;;; as its l0-* twin, so the dispatch shims below extend by one ECASE
;;; branch and the VERIFY-AUTODIFF body is untouched.
;;;
;;; ONE structural difference drives everything here.  OpenCL and L0 SET
;;; each argument against the kernel object as you go; CUDA assembles a
;;; `void** kernelParams` array and hands the whole thing to
;;; cuLaunchKernel.  So a CUDA "kernel" is a record carrying the
;;; CUfunction plus a slot table, every cuda-bind-* writes a persistent
;;; box into a slot, and the launch materialises the array.  The boxes
;;; MUST outlive the binding call (the driver reads them at launch), which
;;; is why they are foreign-alloc'd and owned by the record rather than
;;; stack-allocated the way the L0 binders do it.
;;;
;;; The second difference is local scratch.  There is no per-argument
;;; local allocation in CUDA: a kernel gets ONE dynamic shared block sized
;;; at launch, and each scratch tile is addressed by a byte offset passed
;;; in its ptr slot.  That is exactly what crisp-hoist-cuda emits (bug
;;; 034, `*cuda-shared-scratch-offset*` in src/hoist-cuda/main.lisp), so
;;; %CUDA-SCRATCH-OFFSET reproduces the same running accumulator.

(defvar *cuda-ad-device* nil
  "CUdevice (an INT ordinal, not a handle) bound by RUNTIME-INIT under
   :cuda.  Kept separate from *AD-DEVICE*, which is an L0 pointer handle.")

(defstruct (cuda-kernel (:conc-name cuk-))
  "A CUDA kernel plus the launch state the driver needs at cuLaunchKernel
   time: the assembled parameter slots, the dynamic-shared byte total, and
   the per-scratch-tile offsets handed out so far."
  function
  (slots (make-array 8 :adjustable t :fill-pointer 0 :initial-element nil))
  (shared-bytes 0)
  (scratch-offsets (make-hash-table :test #'eql))
  ;; Managed buffers holding CUtensorMap descriptors bound to this kernel;
  ;; freed with the kernel.
  (tensor-maps nil))

(defun %cuk-set-slot (kernel index nbytes writer)
  "Store the INDEX'th kernel parameter as an NBYTES box filled by WRITER.
   Rebinding a slot frees the previous box — APPLY-PRIMALS rebinds every
   input on every finite-difference step, so not freeing would leak once
   per perturbation."
  (let ((slots (cuk-slots kernel)))
    (loop while (< (fill-pointer slots) (1+ index))
          do (vector-push-extend nil slots))
    (let ((old (aref slots index)))
      (when old (cffi:foreign-free old)))
    (let ((box (cffi:foreign-alloc :uint8 :count nbytes)))
      (loop for i from 0 below nbytes do (setf (cffi:mem-aref box :uint8 i) 0))
      (funcall writer box)
      (setf (aref slots index) box))))

(defun %cuk-set-uint64 (kernel index value)
  (%cuk-set-slot kernel index 8 (lambda (b) (setf (cffi:mem-ref b :uint64) value))))

(defun %cuk-set-pointer (kernel index ptr)
  (%cuk-set-slot kernel index (cffi:foreign-type-size :pointer)
                 (lambda (b) (setf (cffi:mem-ref b :pointer) ptr))))

(defun %cuda-scratch-offset (kernel base-index nbytes)
  "Hand out (idempotently, per BASE-INDEX) this scratch tile's byte offset
   into the kernel's dynamic shared block, growing the block by NBYTES.

   Offsets are 16-byte aligned.  The hoist packs them tightly, but the
   offset is a pure RUNTIME value the kernel adds to its shared base — the
   device code does not assume any particular packing — so aligning is free
   and keeps 128-bit tile loads legal."
  (or (gethash base-index (cuk-scratch-offsets kernel))
      (let ((off (* 16 (ceiling (cuk-shared-bytes kernel) 16))))
        (setf (gethash base-index (cuk-scratch-offsets kernel)) off
              (cuk-shared-bytes kernel) (+ off nbytes))
        off)))

(defun cuda-create-program-and-kernel (context ptx-data kernel-name)
  "CUDA counterpart of OPENCL-CREATE-PROGRAM-AND-KERNEL.  PTX-DATA is the
   raw bytes of a .ptx file (READ-SPV-FILE is byte-oriented and shared by
   all three runtimes); PTX is ASCII text, so it is converted to a string
   and JIT-compiled by the driver.  Returns (values MODULE KERNEL) where
   KERNEL is a CUDA-KERNEL record."
  (declare (ignore context))
  (let* ((ptx (map 'string #'code-char ptx-data))
         (module (cu-module-load-ptx ptx)))
    (cffi:with-foreign-object (fn-out :pointer)
      (let ((err (cu-module-get-function fn-out module kernel-name)))
        (unless (= err +CUDA-SUCCESS+)
          (cu-module-unload module)
          (error "CUDA cuModuleGetFunction(~a) failed: ~D (~a)"
                 kernel-name err (cu-error-string err))))
      (values module
              (make-cuda-kernel :function (cffi:mem-ref fn-out :pointer))))))

(defun cuda-create-float-cell-buffer (context)
  (declare (ignore context))
  (cu-alloc-managed 4))

(defun cuda-write-float-cell (queue buffer value)
  (declare (ignore queue))
  (setf (cffi:mem-ref buffer :float) (cl:float value 1.0)))

(defun cuda-read-float-cell (queue buffer)
  (declare (ignore queue))
  (cffi:mem-ref buffer :float))

(defun cuda-create-float-buffer (context n-elements)
  (declare (ignore context))
  (cu-alloc-managed (* 4 n-elements)))

(defun cuda-write-float-vector (queue buffer values)
  (declare (ignore queue))
  (loop for v in values
        for i from 0
        do (setf (cffi:mem-aref buffer :float i) (cl:float v 1.0))))

(defun cuda-read-float-vector (queue buffer n)
  (declare (ignore queue))
  (loop for i from 0 below n collect (cffi:mem-aref buffer :float i)))

(defun cuda-read-float-vector-elem (queue buffer i)
  (declare (ignore queue))
  (cffi:mem-aref buffer :float i))

(defun cuda-bind-cell-arg (kernel base-index buffer &key (byte-size 4) (offset 0))
  "CUDA cell binding: 3 slots (ptr, parent-byte-size, offset)."
  (%cuk-set-pointer kernel (+ base-index 0) buffer)
  (%cuk-set-uint64  kernel (+ base-index 1) byte-size)
  (%cuk-set-uint64  kernel (+ base-index 2) offset))

(defun cuda-bind-vector-arg (kernel base-index buffer length)
  "CUDA 1-D vector binding: 6 slots.  Same tensor record as L0."
  (%cuk-set-pointer kernel (+ base-index 0) buffer)
  (%cuk-set-uint64  kernel (+ base-index 1) (* 4 length))
  (%cuk-set-uint64  kernel (+ base-index 2) 0)
  (%cuk-set-uint64  kernel (+ base-index 3) 1)
  (%cuk-set-uint64  kernel (+ base-index 4) length)
  (%cuk-set-uint64  kernel (+ base-index 5) length))

(defun cuda-bind-matrix-arg (kernel base-index buffer rows cols)
  "CUDA 2-D matrix binding: 9 slots.  Same tensor record as L0."
  (%cuk-set-pointer kernel (+ base-index 0) buffer)
  (loop for k from 1 below 9
        for v in (list (* 4 rows cols) 0 0 cols 1 rows cols (* rows cols))
        do (%cuk-set-uint64 kernel (+ base-index k) v)))

(defun cuda-bind-uint64-scalar-arg (kernel arg-index value)
  (%cuk-set-uint64 kernel arg-index value))

(defun cuda-bind-float-scalar-arg (kernel arg-index value)
  (%cuk-set-slot kernel arg-index 4
                 (lambda (b) (setf (cffi:mem-ref b :float) (cl:float value 1.0)))))

(defun cuda-bind-int32-scalar-arg (kernel arg-index value)
  (%cuk-set-slot kernel arg-index 4
                 (lambda (b) (setf (cffi:mem-ref b :int32) value))))

(defun cuda-bind-struct-by-value-arg (kernel arg-index fields total-bytes)
  (%cuk-set-slot
   kernel arg-index total-bytes
   (lambda (b)
     (dolist (f fields)
       (let ((offset (getf f :offset))
             (ftype  (getf f :ftype))
             (value  (getf f :value)))
         (case ftype
           (:float (setf (cffi:mem-ref (cffi:inc-pointer b offset) :float)
                         (cl:float value 1.0)))
           (:int32 (setf (cffi:mem-ref (cffi:inc-pointer b offset) :int32) value))
           ((:half :bfloat16) (%vad-pack-16bit b offset ftype value))   ; 225 (BUG 202)
           (t (error "cuda-bind-struct-by-value-arg: unsupported ftype ~A" ftype))))))))

(defun cuda-bind-local-scratch-cell-arg (kernel base-index byte-size)
  "CUDA local scratch cell: the ptr slot carries a dynamic-shared OFFSET."
  (let ((off (%cuda-scratch-offset kernel base-index byte-size)))
    (%cuk-set-uint64 kernel (+ base-index 0) off)
    (%cuk-set-uint64 kernel (+ base-index 1) byte-size)
    (%cuk-set-uint64 kernel (+ base-index 2) 0)))

(defun cuda-bind-local-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "CUDA local scratch vector: 6 slots, ptr = dynamic-shared offset."
  (let* ((byte-size (* n-elements elem-bytes))
         (off (%cuda-scratch-offset kernel base-index byte-size)))
    (%cuk-set-uint64 kernel (+ base-index 0) off)
    (loop for k from 1 below 6
          for v in (list byte-size 0 1 n-elements n-elements)
          do (%cuk-set-uint64 kernel (+ base-index k) v))))

(defun cuda-bind-local-scratch-matrix-arg (kernel base-index rows cols elem-bytes)
  "CUDA local scratch matrix: 9 slots, ptr = dynamic-shared offset."
  (let* ((byte-size (* rows cols elem-bytes))
         (off (%cuda-scratch-offset kernel base-index byte-size)))
    (%cuk-set-uint64 kernel (+ base-index 0) off)
    (loop for k from 1 below 9
          for v in (list byte-size 0 0 cols 1 rows cols (* rows cols))
          do (%cuk-set-uint64 kernel (+ base-index k) v))))

;;; --- rank-N local scratch (a RING is the rank-3 case) -----------------
;;;
;;; A ring is ONE rank-(1+N) scratch tensor whose dim 0 IS the slot, so a
;;; two-deep ring of 4x4 tiles is `(tensor float 3 :local :compact :last)`
;;; with dims (2 4 4) and a 12-slot descriptor.  Before this existed the
;;; arg-width dispatch had cases for 9 (matrix) and 6 (vector) and sent
;;; EVERYTHING ELSE to the 3-slot cell binder -- so a ring bound 3 of its 12
;;; slots and the launch died on the first unbound one:
;;;
;;;     CUDA launch: kernel param slot 3 of 30 was never bound
;;;
;;; The descriptor layout is the same tensor record every other binder uses,
;;; generalised to rank N:  ptr, byte_size, offset[0..N-1], stride[0..N-1],
;;; extent[0..N-1], length.  Strides are compact/:last -- innermost dim has
;;; stride 1, each outer dim the product of the dims inside it.
(defun %scratch-tensor-record (dims elem-bytes)
  "The (BYTE-SIZE . TAIL) tensor record for a compact :last rank-N scratch
   tile of DIMS.  TAIL is offsets, strides, extents, length -- everything
   after the pointer slot."
  (let* ((rank (length dims))
         (n-elements (reduce #'* dims))
         (byte-size (* n-elements elem-bytes))
         (offsets (make-list rank :initial-element 0))
         (strides (let ((acc 1))
                    (reverse (loop for d in (reverse dims)
                                   collect acc
                                   do (setf acc (* acc d)))))))
    (cons byte-size
          (append offsets strides (copy-list dims) (list n-elements)))))

(defun cuda-bind-local-scratch-tensor-arg (kernel base-index dims elem-bytes)
  "CUDA rank-N local scratch: 2+3N slots, ptr slot = dynamic-shared offset."
  (let* ((record (%scratch-tensor-record dims elem-bytes))
         (byte-size (car record))
         (off (%cuda-scratch-offset kernel base-index byte-size)))
    (%cuk-set-uint64 kernel (+ base-index 0) off)
    (loop for v in (cons byte-size (cdr record))
          for k from 1
          do (%cuk-set-uint64 kernel (+ base-index k) v))))

(defun opencl-bind-local-scratch-tensor-arg (kernel base-index dims elem-bytes)
  "OpenCL rank-N local scratch: slot 0 is the local-mem allocation."
  (let* ((record (%scratch-tensor-record dims elem-bytes))
         (byte-size (car record)))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) byte-size (cffi:null-pointer)))
    (loop for v in (cons byte-size (cdr record))
          for k from 1
          do (cffi:with-foreign-object (p :uint64)
               (setf (cffi:mem-ref p :uint64) v)
               (check-cl (cl-set-kernel-arg kernel (+ base-index k)
                                            (cffi:foreign-type-size :uint64) p))))))

(defun l0-bind-local-scratch-tensor-arg (kernel base-index dims elem-bytes)
  "L0 rank-N local scratch: NULL pArgValue + byte-size for the local alloc."
  (let* ((record (%scratch-tensor-record dims elem-bytes))
         (byte-size (car record)))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                            byte-size (cffi:null-pointer)))
    (loop for v in (cons byte-size (cdr record))
          for k from 1
          do (cffi:with-foreign-object (p :uint64)
               (setf (cffi:mem-ref p :uint64) v)
               (check-ze (ze-kernel-set-argument-value kernel (+ base-index k)
                                                       (cffi:foreign-type-size :uint64) p))))))

(defun bind-local-scratch-tensor-arg (kernel base-index dims elem-bytes)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-local-scratch-tensor-arg)
             (:l0     'l0-bind-local-scratch-tensor-arg)
             (:cuda   'cuda-bind-local-scratch-tensor-arg))
           kernel base-index dims elem-bytes))

;;; --- TMA: the CUtensorMap descriptor implicit arg ---------------------
;;;
;;; A `:block` (Hopper TMA) kernel takes a CUtensorMap descriptor that the
;;; HOST builds — Crisp mints it as an implicit param, and the .metacrisp
;;; carries its full shape (:describes / :element-type / :rank / :box-dims /
;;; :layout / :swizzle).  crisp-hoist-cuda already emits exactly this encode
;;; in %cuda-emit-tensor-map-encode (src/hoist-cuda/main.lisp:908); the code
;;; below is that emitter transliterated into driver calls, including its
;;; gdim/gstride ordering rules, so the two cannot drift on the interesting
;;; part.
;;;
;;; Measured note: only the FORWARD kernel of a differentiated TMA spec
;;; carries a tensor-map.  The backward's implicit params are scratch tiles
;;; only — it replays the primal without the bulk copy.

(defun %cuda-tensor-map-dtype (elem-type)
  "CUtensorMapDataType for a Crisp element type."
  (let ((n (string-downcase (string elem-type))))
    (cond ((string= n "float")  +CU-TENSOR-MAP-DATA-TYPE-FLOAT32+)
          ((string= n "double") +CU-TENSOR-MAP-DATA-TYPE-FLOAT64+)
          (t (error "cuTensorMapEncodeTiled: unsupported element type ~a (need float/double)"
                    elem-type)))))

(defun cuda-bind-tensor-map-arg (kernel arg-index tm-param described-buffer
                                 described-extents described-strides)
  "Encode a CUtensorMap for TM-PARAM (a :kind :tensor-map implicit-param
   plist) over the already-allocated DESCRIBED-BUFFER, and bind the
   descriptor into slot ARG-INDEX -- Endeavour 210: BY VALUE, all 128 bytes
   (the kernel's __grid_constant__ parameter), not its device pointer.

   DESCRIBED-EXTENTS / DESCRIBED-STRIDES are the described tensor's own
   extents and strides in ELEMENT units, outermost-first — the same values
   the matrix/vector binders write into its tensor record.

   The descriptor lives in managed memory: cuTensorMapEncodeTiled requires
   64-byte alignment and cuMemAllocManaged gives at least 256, and the same
   pointer is readable by the device, so the hoist's separate
   cuMemAlloc + cuMemcpyHtoD collapses into one allocation."
  (unless (cu-tensor-map-available-p)
    (error "VERIFY-AUTODIFF: this kernel needs a CUtensorMap (TMA), but the loaded CUDA driver does not export cuTensorMapEncodeTiled."))
  (let* ((rank    (getf tm-param :rank))
         (box     (getf tm-param :box-dims))
         (elem    (getf tm-param :element-type))
         (dtype   (%cuda-tensor-map-dtype elem))
         (ebytes  (if (string-equal (string elem) "double") 8 4))
         (swz-p   (eq (getf tm-param :swizzle) :128b))
         (col-p   (and swz-p (eq (getf tm-param :layout) :col-major)))
         (swz     (if swz-p +CU-TENSOR-MAP-SWIZZLE-128B+ +CU-TENSOR-MAP-SWIZZLE-NONE+))
         (desc    (cu-alloc-managed +CU-TENSOR-MAP-BYTES+))
         ;; gdim: a 128B-swizzle col-major describe has K contiguous, so its
         ;; extents go in order; otherwise the row-major reversal.
         (gdim    (if col-p
                      described-extents
                      (reverse described-extents)))
         ;; gstride: rank-1 entries, in BYTES, over the non-innermost dims.
         (gstr    (when (> rank 1)
                    (if col-p
                        (loop for k from (1- rank) downto 1
                              collect (* (nth k described-strides) ebytes))
                        (loop for k from (- rank 2) downto 0
                              collect (* (nth k described-strides) ebytes)))))
         ;; boxDim: tile dims innermost-first — correct for both layouts.
         (bdim    (reverse box)))
    (push desc (cuk-tensor-maps kernel))
    (cffi:with-foreign-objects ((p-gdim :uint64 rank)
                                (p-gstr :uint64 (max 1 (1- rank)))
                                (p-box  :uint32 rank)
                                (p-els  :uint32 rank))
      (loop for v in gdim for i from 0
            do (setf (cffi:mem-aref p-gdim :uint64 i) v))
      (loop for v in gstr for i from 0
            do (setf (cffi:mem-aref p-gstr :uint64 i) v))
      (loop for v in bdim for i from 0
            do (setf (cffi:mem-aref p-box :uint32 i) v))
      (loop for i from 0 below rank
            do (setf (cffi:mem-aref p-els :uint32 i) 1))
      (check-cu (cu-tensor-map-encode-tiled
                 desc dtype rank
                 described-buffer p-gdim
                 (if (> rank 1) p-gstr (cffi:null-pointer))
                 p-box p-els
                 +CU-TENSOR-MAP-INTERLEAVE-NONE+ swz
                 +CU-TENSOR-MAP-L2-PROMOTION-NONE+
                 +CU-TENSOR-MAP-FLOAT-OOB-FILL-NONE+)))
    ;; Endeavour 210 (option B): the kernel takes the descriptor BY VALUE (__grid_constant__), so
    ;; the slot holds the 128 bytes themselves, not a pointer to them.
    (%cuk-set-slot kernel arg-index +CU-TENSOR-MAP-BYTES+
                   (lambda (b)
                     (loop for i from 0 below +CU-TENSOR-MAP-BYTES+
                           do (setf (cffi:mem-aref b :uint8 i) (cffi:mem-aref desc :uint8 i)))))))

(defconstant +cuda-default-shared-cap+ 49152
  "Default per-block dynamic shared limit.  Above this a kernel must opt in
   via cuFuncSetAttribute or the launch fails with INVALID_VALUE.")

(defun cuda-launch-kernel-1d (queue kernel &key (global-size 1) (group-size 1))
  "CUDA launch: GLOBAL-SIZE blocks of GROUP-SIZE threads, carrying the
   accumulated dynamic-shared block.  Matches the L0 shim's semantics,
   where GLOBAL-SIZE is the group COUNT (grid dim), not a global work size."
  (declare (ignore queue))
  (let* ((slots (cuk-slots kernel))
         (n (fill-pointer slots))
         (shared (cuk-shared-bytes kernel)))
    (loop for i from 0 below n
          when (null (aref slots i))
            do (error "CUDA launch: kernel param slot ~D of ~D was never bound -- the runner's ABI view disagrees with the kernel's physical signature." i n))
    (when (> shared +cuda-default-shared-cap+)
      (check-cu (cu-func-set-attribute
                 (cuk-function kernel)
                 +CU-FUNC-ATTRIBUTE-MAX-DYNAMIC-SHARED-SIZE-BYTES+
                 shared)))
    (cffi:with-foreign-object (params :pointer (max n 1))
      (loop for i from 0 below n
            do (setf (cffi:mem-aref params :pointer i) (aref slots i)))
      (check-cu (cu-launch-kernel (cuk-function kernel)
                                  global-size 1 1
                                  group-size 1 1
                                  shared
                                  (cffi:null-pointer)
                                  params
                                  (cffi:null-pointer))))
    (check-cu (cu-ctx-synchronize))))

(defun cuda-release-kernel (kernel)
  "Free every parameter box and CUtensorMap descriptor owned by KERNEL."
  (let ((slots (cuk-slots kernel)))
    (loop for i from 0 below (fill-pointer slots)
          for box = (aref slots i)
          when box do (cffi:foreign-free box) (setf (aref slots i) nil))
    (setf (fill-pointer slots) 0))
  (dolist (tm (cuk-tensor-maps kernel)) (cu-free tm))
  (setf (cuk-tensor-maps kernel) nil))


;;; ======================================================================
;;; === Dispatch shims ===================================================
;;; ======================================================================
;;;
;;; Bare-name helpers that pick between :opencl, :l0 and :cuda on
;;; (*ad-runtime*).  VERIFY-AUTODIFF's body calls these unprefixed names,
;;; so flipping the runtime is a single defvar setf.
;;;
;;; Implementation note: the shims dispatch via (funcall (ecase ...) args)
;;; instead of (ecase ... (:opencl (opencl-foo args))).  The funcall form
;;; keeps the impl-fn symbols quoted ('opencl-foo, 'l0-foo) so they do
;;; NOT appear as "(opencl-foo " patterns -- which keeps text-level
;;; rename passes from accidentally turning the shims into infinite
;;; self-recursion.  Yes, this is ugly; it is also the smallest change
;;; that keeps the verify-autodiff body identical-looking under any
;;; runtime.

(defun create-program-and-kernel (context spv-data kernel-name)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-create-program-and-kernel)
             (:l0     'l0-create-program-and-kernel)
             (:cuda   'cuda-create-program-and-kernel))
           context spv-data kernel-name))

(defun create-float-cell-buffer (context)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-create-float-cell-buffer)
             (:l0     'l0-create-float-cell-buffer)
             (:cuda   'cuda-create-float-cell-buffer))
           context))

(defun write-float-cell (queue buffer value)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-write-float-cell)
             (:l0     'l0-write-float-cell)
             (:cuda   'cuda-write-float-cell))
           queue buffer value))

(defun read-float-cell (queue buffer)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-read-float-cell)
             (:l0     'l0-read-float-cell)
             (:cuda   'cuda-read-float-cell))
           queue buffer))

(defun bind-cell-arg (kernel base-index buffer &key (byte-size 4) (offset 0))
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-cell-arg)
             (:l0     'l0-bind-cell-arg)
             (:cuda   'cuda-bind-cell-arg))
           kernel base-index buffer :byte-size byte-size :offset offset))

(defun launch-kernel-1d (queue kernel &key (global-size 1) (group-size 1))
  ;; BUG 084 / endeavour 179: zeroes newly bound global implicit scratch ONCE, never between
  ;; re-launches, so a kernel that leaves state behind fails here.  See %VAD-ZERO-GLOBAL-SCRATCH.
  (%vad-zero-global-scratch)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-launch-kernel-1d)
             (:l0     'l0-opencl-launch-kernel-1d)
             (:cuda   'cuda-launch-kernel-1d))
           queue kernel :global-size global-size :group-size group-size))

(defun create-float-buffer (context n-elements)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-create-float-buffer)
             (:l0     'l0-create-float-buffer)
             (:cuda   'cuda-create-float-buffer))
           context n-elements))

(defun write-float-vector (queue buffer values)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-write-float-vector)
             (:l0     'l0-write-float-vector)
             (:cuda   'cuda-write-float-vector))
           queue buffer values))

(defun write-half-vector (queue buffer values)
  "Endeavour 163: the binary16 counterpart of WRITE-FLOAT-VECTOR, for a kernel input whose
   declared element type is `half` or `bfloat16`.

   No :cuda arm.  VERIFY-AUTODIFF only reaches CUDA when a spec pins [CUDA], and no 16-bit spec
   does yet; a clear refusal beats a silently wrong buffer if one ever does."
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-write-half-vector)
             (:l0     'l0-write-half-vector)
             (:cuda   (error "VERIFY-AUTODIFF: 16-bit inputs are not implemented for the CUDA runtime yet.")))
           queue buffer values))

(defun %vad-write-input-vector (queue desc values)
  "Writes VALUES into DESC's device buffer using the element width DESC declares.
   Falls back to the float writer, so any descriptor without :elem-bytes behaves exactly as it
   did before 16-bit inputs existed."
  (case (getf desc :elem-bytes)
    (2 (write-half-vector queue (getf desc :buffer) values))
    ;; Endeavour 228: a 32-bit integer vector (offsets, indices), written as integers.  It is never
    ;; perturbed -- only the at.<name> input is -- and its _GRAD buffer stays the zeroed float one.
    ((:uint32 :int32) (%vad-write-int-vector queue (getf desc :buffer) values (getf desc :elem-bytes)))
    (t (write-float-vector queue (getf desc :buffer) values))))

(defun %vad-write-int-vector (queue buffer values ctype)
  "Endeavour 228: writes VALUES (numbers, rounded) into BUFFER as 32-bit integers of CFFI type
   CTYPE (:uint32 or :int32), through the runtime-generic write-bytes-to-buffer.  For integer
   vector inputs such as a reduce-segments kernel's CSR offsets."
  (let ((n (length values)))
    (cffi:with-foreign-object (raw ctype (max n 1))
      (loop for v in values
            for i from 0
            do (setf (cffi:mem-aref raw ctype i) (round v)))
      (write-bytes-to-buffer queue buffer raw (* 4 n)))))

(defun read-float-vector (queue buffer n)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-read-float-vector)
             (:l0     'l0-opencl-read-float-vector)
             (:cuda   'cuda-read-float-vector))
           queue buffer n))

(defun read-float-vector-elem (queue buffer i)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-read-float-vector-elem)
             (:l0     'l0-opencl-read-float-vector-elem)
             (:cuda   'cuda-read-float-vector-elem))
           queue buffer i))

(defun bind-vector-arg (kernel base-index buffer length)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-vector-arg)
             (:l0     'l0-bind-vector-arg)
             (:cuda   'cuda-bind-vector-arg))
           kernel base-index buffer length))

(defun bind-matrix-arg (kernel base-index buffer rows cols)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-matrix-arg)
             (:l0     'l0-bind-matrix-arg)
             (:cuda   'cuda-bind-matrix-arg))
           kernel base-index buffer rows cols))

(defun bind-local-scratch-matrix-arg (kernel base-index rows cols elem-bytes)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-local-scratch-matrix-arg)
             (:l0     'l0-bind-local-scratch-matrix-arg)
             (:cuda   'cuda-bind-local-scratch-matrix-arg))
           kernel base-index rows cols elem-bytes))

(defun bind-uint64-scalar-arg (kernel arg-index value)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-uint64-scalar-arg)
             (:l0     'l0-bind-uint64-scalar-arg)
             (:cuda   'cuda-bind-uint64-scalar-arg))
           kernel arg-index value))

(defun bind-float-scalar-arg (kernel arg-index value)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-float-scalar-arg)
             (:l0     'l0-bind-float-scalar-arg)
             (:cuda   'cuda-bind-float-scalar-arg))
           kernel arg-index value))

(defun bind-int32-scalar-arg (kernel arg-index value)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-int32-scalar-arg)
             (:l0     'l0-bind-int32-scalar-arg)
             (:cuda   'cuda-bind-int32-scalar-arg))
           kernel arg-index value))

(defun bind-struct-by-value-arg (kernel arg-index fields total-bytes)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-struct-by-value-arg)
             (:l0     'l0-bind-struct-by-value-arg)
             (:cuda   'cuda-bind-struct-by-value-arg))
           kernel arg-index fields total-bytes))

;;; --- Byte-level buffer I/O dispatchers --------------------------------
;;;
;;; A handful of call sites in %vad-* and VERIFY-AUTODIFF copy raw bytes
;;; in or out of buffers that don't fit the float-cell / float-vector
;;; abstractions: :scalar-ulong grad buffers (8 bytes), :struct-by-value
;;; grad shadows (NBYTES), and vector outputs in %vad-read-y.  These
;;; dispatchers wrap those copies.
;;;
;;; Under :opencl the host pointer is staged in/out via cl-enqueue-*.
;;; Under :l0 the USM-shared pointer IS the host pointer, and under :cuda
;;; the managed (unified) pointer likewise, so both copies collapse to a
;;; memcpy.

(defun write-bytes-to-buffer (queue buffer host-ptr nbytes)
  "Copies NBYTES from host-pointer HOST-PTR into runtime BUFFER."
  (ecase *ad-runtime*
    (:opencl
     (check-cl (cl-enqueue-write-buffer queue buffer 1 0 nbytes host-ptr
                                        0 (cffi:null-pointer) (cffi:null-pointer))))
    ((:l0 :cuda)
     (loop for i from 0 below nbytes
           do (setf (cffi:mem-aref buffer :uint8 i)
                    (cffi:mem-aref host-ptr :uint8 i))))))

(defun read-bytes-from-buffer (queue buffer host-ptr nbytes)
  "Copies NBYTES from runtime BUFFER into host-pointer HOST-PTR."
  (ecase *ad-runtime*
    (:opencl
     (check-cl (cl-enqueue-read-buffer queue buffer 1 0 nbytes host-ptr
                                       0 (cffi:null-pointer) (cffi:null-pointer))))
    ((:l0 :cuda)
     (loop for i from 0 below nbytes
           do (setf (cffi:mem-aref host-ptr :uint8 i)
                    (cffi:mem-aref buffer :uint8 i))))))

;;; --- Local-scratch vector binding -------------------------------------
;;;
;;; The AD pass auto-mints a `<tile>_ADJ` shadow next to every local-mem
;;; tile that participates in a load-tile-at / store-tile-at AD
;;; expansion (and the original tile itself is also a kernel param under
;;; that rewriting).  These show up as 6-arg vector descriptors with
;;; `:local` addrspace at the start of the backward kernel's arg list,
;;; before the forward primals.
;;;
;;; Binding a :local pointer differs from binding a :global pointer:
;;;   - the pointer arg is set with HOST_PTR = NULL and arg-size =
;;;     bytes-of-local-mem-to-allocate (the runtime allocates the local
;;;     memory at launch time)
;;;   - the 5 i64 metadata args (byte_size, offset, stride[0], extent[0],
;;;     length) are set to their normal compact-vector values
;;;
;;; Both OpenCL and L0 use the same wire form.

(defun opencl-bind-local-scratch-cell-arg (kernel base-index byte-size)
  "Binds a :local addrspace cell at BASE-INDEX (3 args)."
  (cffi:with-foreign-objects ((arg1 :uint64) (arg2 :uint64))
    (setf (cffi:mem-ref arg1 :uint64) byte-size
          (cffi:mem-ref arg2 :uint64) 0)
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) byte-size (cffi:null-pointer)))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 1) (cffi:foreign-type-size :uint64) arg1))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 2) (cffi:foreign-type-size :uint64) arg2))))

(defun l0-bind-local-scratch-cell-arg (kernel base-index byte-size)
  "L0 counterpart: NULL pArgValue + byte-size for the local mem alloc."
  (cffi:with-foreign-objects ((p-bs :uint64) (p-off :uint64))
    (setf (cffi:mem-ref p-bs :uint64) byte-size
          (cffi:mem-ref p-off :uint64) 0)
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0) byte-size (cffi:null-pointer)))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 1) (cffi:foreign-type-size :uint64) p-bs))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 2) (cffi:foreign-type-size :uint64) p-off))))

(defun bind-local-scratch-cell-arg (kernel base-index byte-size)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-local-scratch-cell-arg)
             (:l0     'l0-bind-local-scratch-cell-arg)
             (:cuda   'cuda-bind-local-scratch-cell-arg))
           kernel base-index byte-size))

(defun opencl-bind-local-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "Binds a :local addrspace 1D-compact scratch vector at BASE-INDEX (6 args)."
  (let ((byte-size (* n-elements elem-bytes)))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 0) byte-size (cffi:null-pointer))))
  (cffi:with-foreign-objects ((arg1 :uint64) (arg2 :uint64)
                              (arg3 :uint64) (arg4 :uint64) (arg5 :uint64))
    (setf (cffi:mem-ref arg1 :uint64) (* n-elements elem-bytes) ; parent byte_size
          (cffi:mem-ref arg2 :uint64) 0                          ; offset
          (cffi:mem-ref arg3 :uint64) 1                          ; stride[0]
          (cffi:mem-ref arg4 :uint64) n-elements                 ; extent[0]
          (cffi:mem-ref arg5 :uint64) n-elements)                ; length
    (check-cl (cl-set-kernel-arg kernel (+ base-index 1) (cffi:foreign-type-size :uint64) arg1))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 2) (cffi:foreign-type-size :uint64) arg2))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 3) (cffi:foreign-type-size :uint64) arg3))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 4) (cffi:foreign-type-size :uint64) arg4))
    (check-cl (cl-set-kernel-arg kernel (+ base-index 5) (cffi:foreign-type-size :uint64) arg5))))

(defun opencl-bind-local-scratch-matrix-arg (kernel base-index rows cols elem-bytes)
  "Endeavor 145 (P6): binds a :local addrspace 2-D compact scratch matrix (9 args).
   Slot 0 is the local-memory allocation (size, NULL pointer); the rest is the tensor
   record, row-major."
  (check-cl (cl-set-kernel-arg kernel (+ base-index 0) (* rows cols elem-bytes)
                               (cffi:null-pointer)))
  (cffi:with-foreign-objects ((a1 :uint64) (a2 :uint64) (a3 :uint64) (a4 :uint64)
                              (a5 :uint64) (a6 :uint64) (a7 :uint64) (a8 :uint64))
    (setf (cffi:mem-ref a1 :uint64) (* rows cols elem-bytes)
          (cffi:mem-ref a2 :uint64) 0
          (cffi:mem-ref a3 :uint64) 0
          (cffi:mem-ref a4 :uint64) cols
          (cffi:mem-ref a5 :uint64) 1
          (cffi:mem-ref a6 :uint64) rows
          (cffi:mem-ref a7 :uint64) cols
          (cffi:mem-ref a8 :uint64) (* rows cols))
    (loop for k from 1 below 9
          for obj in (list a1 a2 a3 a4 a5 a6 a7 a8)
          do (check-cl (cl-set-kernel-arg kernel (+ base-index k)
                                          (cffi:foreign-type-size :uint64) obj)))))

(defun l0-bind-local-scratch-matrix-arg (kernel base-index rows cols elem-bytes)
  "L0 counterpart: NULL pArgValue + byte-size for the local mem alloc, then the 8
   tensor-record scalars."
  (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                          (* rows cols elem-bytes) (cffi:null-pointer)))
  (cffi:with-foreign-objects ((a1 :uint64) (a2 :uint64) (a3 :uint64) (a4 :uint64)
                              (a5 :uint64) (a6 :uint64) (a7 :uint64) (a8 :uint64))
    (setf (cffi:mem-ref a1 :uint64) (* rows cols elem-bytes)
          (cffi:mem-ref a2 :uint64) 0
          (cffi:mem-ref a3 :uint64) 0
          (cffi:mem-ref a4 :uint64) cols
          (cffi:mem-ref a5 :uint64) 1
          (cffi:mem-ref a6 :uint64) rows
          (cffi:mem-ref a7 :uint64) cols
          (cffi:mem-ref a8 :uint64) (* rows cols))
    (loop for k from 1 below 9
          for obj in (list a1 a2 a3 a4 a5 a6 a7 a8)
          do (check-ze (ze-kernel-set-argument-value kernel (+ base-index k)
                                                     (cffi:foreign-type-size :uint64) obj)))))

(defun l0-bind-local-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "L0 counterpart: NULL pArgValue + byte-size for the local mem alloc."
  (let ((byte-size (* n-elements elem-bytes)))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                            byte-size (cffi:null-pointer))))
  (cffi:with-foreign-objects ((arg1 :uint64) (arg2 :uint64)
                              (arg3 :uint64) (arg4 :uint64) (arg5 :uint64))
    (setf (cffi:mem-ref arg1 :uint64) (* n-elements elem-bytes)
          (cffi:mem-ref arg2 :uint64) 0
          (cffi:mem-ref arg3 :uint64) 1
          (cffi:mem-ref arg4 :uint64) n-elements
          (cffi:mem-ref arg5 :uint64) n-elements)
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 1)
                                            (cffi:foreign-type-size :uint64) arg1))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 2)
                                            (cffi:foreign-type-size :uint64) arg2))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 3)
                                            (cffi:foreign-type-size :uint64) arg3))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 4)
                                            (cffi:foreign-type-size :uint64) arg4))
    (check-ze (ze-kernel-set-argument-value kernel (+ base-index 5)
                                            (cffi:foreign-type-size :uint64) arg5))))

(defun bind-local-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  (funcall (ecase *ad-runtime*
             (:opencl 'opencl-bind-local-scratch-vector-arg)
             (:l0     'l0-bind-local-scratch-vector-arg)
             (:cuda   'cuda-bind-local-scratch-vector-arg))
           kernel base-index n-elements elem-bytes))


;;; ======================================================================
;;; === GLOBAL scratch binding (BUG 084) =================================
;;; ======================================================================
;;;
;;; Until this existed, %VAD-BIND-IMPLICIT-PARAM dispatched purely on :arg-width and every
;;; branch bound a LOCAL scratch tile -- NULL pArgValue plus a byte size, which is how you ask
;;; L0 for shared local memory.  A :global scratch buffer is not that.  It is an ordinary
;;; ptr addrspace(1) kernel parameter that needs a real allocation, so binding it as SLM handed
;;; the kernel a bogus global pointer and the first write took the device down with
;;; ZE_RESULT_ERROR_DEVICE_LOST.  It was not a compiler fault at all: the kernels build
;;; correctly and run correctly under the L0 hoister, which allocates these properly.
;;;
;;; THIS BLOCKED EVERY GRID-LEVEL GRADIENT, not one spec.  A stage-2 reduction is cross-workgroup
;;; by definition, and the only memory two workgroups share is global -- so no grid reduction
;;; could have its gradient measured against a finite difference.  Endeavour 175 had already
;;; produced three constructs that compiled clean and returned silently wrong gradients
;;; (BUG 073, 077, 081), each caught ONLY by a finite difference, so the missing check was the
;;; one that matters most here.
;;;
;;; THE BUFFERS ARE ZERO-FILLED, which is load-bearing rather than tidiness.  grid-reduce-last-man!
;;; draws tickets from a global counter and elects the workgroup that draws num_groups-1; if that
;;; counter starts at garbage, either no workgroup elects itself (the answer is never stored) or
;;; several do.  The L0 hoister zero-initialises these for the same reason.

(defvar *vad-global-scratch-allocs* nil
  "Device allocations made for :global implicit scratch params, freed by RUNTIME-SHUTDOWN.
   Kept because these are per-launch buffers with no other owner -- the descriptor args that
   reference them are plain integers, so nothing else holds the pointer.")

(defun l0-bind-global-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "Binds a :global 1-D compact scratch vector at BASE-INDEX (6 args).
   Unlike the :local twin the first arg is a real device POINTER, not a byte size with a null
   value; the five descriptor words that follow are identical."
  (let* ((byte-size (* n-elements elem-bytes))
         (buf (l0-alloc-shared *ad-context* byte-size (max elem-bytes 4))))
    (push (cons buf byte-size) *vad-global-scratch-allocs*)
    (cffi:with-foreign-object (pp :pointer)
      (setf (cffi:mem-ref pp :pointer) buf)
      (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                              (cffi:foreign-type-size :pointer) pp)))
    (cffi:with-foreign-objects ((arg1 :uint64) (arg2 :uint64)
                                (arg3 :uint64) (arg4 :uint64) (arg5 :uint64))
      (setf (cffi:mem-ref arg1 :uint64) byte-size
            (cffi:mem-ref arg2 :uint64) 0
            (cffi:mem-ref arg3 :uint64) 1
            (cffi:mem-ref arg4 :uint64) n-elements
            (cffi:mem-ref arg5 :uint64) n-elements)
      (loop for k from 1 to 5
            for a in (list arg1 arg2 arg3 arg4 arg5)
            do (check-ze (ze-kernel-set-argument-value kernel (+ base-index k)
                                                       (cffi:foreign-type-size :uint64) a))))))

(defun l0-bind-global-scratch-cell-arg (kernel base-index byte-size)
  "Binds a :global scratch cell at BASE-INDEX (3 args: pointer, byte-size, offset)."
  (let ((buf (l0-alloc-shared *ad-context* byte-size (max byte-size 4))))
    (push (cons buf byte-size) *vad-global-scratch-allocs*)
    (cffi:with-foreign-objects ((pp :pointer) (p-bs :uint64) (p-off :uint64))
      (setf (cffi:mem-ref pp :pointer) buf
            (cffi:mem-ref p-bs :uint64) byte-size
            (cffi:mem-ref p-off :uint64) 0)
      (check-ze (ze-kernel-set-argument-value kernel (+ base-index 0)
                                              (cffi:foreign-type-size :pointer) pp))
      (check-ze (ze-kernel-set-argument-value kernel (+ base-index 1)
                                              (cffi:foreign-type-size :uint64) p-bs))
      (check-ze (ze-kernel-set-argument-value kernel (+ base-index 2)
                                              (cffi:foreign-type-size :uint64) p-off)))))

(defun %vad-global-scratch-unsupported (what)
  (error "VERIFY-AUTODIFF: this kernel has a :global implicit scratch ~a, which only the :l0 and :cuda runtimes can allocate today; current runtime is ~A.  The :global path was added for BUG 084 against L0 because that is where the grid-level reductions are verified; the CUDA twin is the same shape (cuMemAlloc plus the same descriptor words) and simply has not been needed yet."
         what *ad-runtime*))

(defun cuda-bind-global-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "CUDA twin of L0-BIND-GLOBAL-SCRATCH-VECTOR-ARG (endeavour 228): a :global 1-D compact scratch
   vector at BASE-INDEX (6 slots).  The first slot is a real device pointer to managed memory
   (host-addressable, as zeMemAllocShared is); the five descriptor words are the L0 path's."
  (let* ((byte-size (* n-elements elem-bytes))
         (buf (cu-alloc-managed byte-size)))
    (push (cons buf byte-size) *vad-global-scratch-allocs*)
    (%cuk-set-pointer kernel (+ base-index 0) buf)
    (loop for k from 1 below 6
          for v in (list byte-size 0 1 n-elements n-elements)
          do (%cuk-set-uint64 kernel (+ base-index k) v))))

(defun cuda-bind-global-scratch-cell-arg (kernel base-index byte-size)
  "CUDA twin of L0-BIND-GLOBAL-SCRATCH-CELL-ARG (endeavour 228): a :global scratch cell at
   BASE-INDEX (3 slots: pointer, byte-size, offset), in managed memory."
  (let ((buf (cu-alloc-managed byte-size)))
    (push (cons buf byte-size) *vad-global-scratch-allocs*)
    (%cuk-set-pointer kernel (+ base-index 0) buf)
    (%cuk-set-uint64  kernel (+ base-index 1) byte-size)
    (%cuk-set-uint64  kernel (+ base-index 2) 0)))

(defun bind-global-scratch-vector-arg (kernel base-index n-elements elem-bytes)
  "Binds a :global implicit scratch vector for the active runtime (L0 or CUDA; OpenCL refused)."
  (ecase *ad-runtime*
    (:l0     (l0-bind-global-scratch-vector-arg kernel base-index n-elements elem-bytes))
    (:cuda   (cuda-bind-global-scratch-vector-arg kernel base-index n-elements elem-bytes))
    (:opencl (%vad-global-scratch-unsupported "vector"))))

(defun bind-global-scratch-cell-arg (kernel base-index byte-size)
  "Binds a :global implicit scratch cell for the active runtime (L0 or CUDA; OpenCL refused)."
  (ecase *ad-runtime*
    (:l0     (l0-bind-global-scratch-cell-arg kernel base-index byte-size))
    (:cuda   (cuda-bind-global-scratch-cell-arg kernel base-index byte-size))
    (:opencl (%vad-global-scratch-unsupported "cell"))))

(defvar *vad-global-scratch-zeroed* nil
  "Entries of *VAD-GLOBAL-SCRATCH-ALLOCS* already zeroed (compared by EQ).  Endeavour 179: each
   buffer is zeroed ONCE, before the first launch that sees it, never again.")

(defun %vad-zero-global-scratch ()
  "Zeroes each :global implicit scratch buffer ONCE -- before the first launch after it was bound
   -- and then never again, however many times the kernel is re-launched.

   Endeavour 179 reversed BUG 084's fix on purpose.  BUG 084 re-zeroed before EVERY launch,
   because grid-reduce-last-man!'s ticket counter was never reset by the kernel: zero it once and
   the first launch elects correctly, but on the second it starts at num_groups, nobody draws
   the winning ticket, and the result is never written (measured: analytical 1.0 against a
   numerical 0.0).  That made VERIFY-AUTODIFF pass while any real host program that launched
   the kernel twice got a stale answer.  The kernel now resets its own counter, and the harness
   stops hiding the problem: VERIFY-AUTODIFF re-launches the forward kernel once per
   finite-difference probe, which makes every last-man AD spec a relaunch test.

   The one zeroing that remains is the kernel's documented precondition: an implicit counter
   must start at zero, as the L0 hoist arranges at setup.  A kernel that leaves any OTHER global
   scratch dirty across launches will now fail here, and should.

   Endeavour 228: CUDA too.  Its buffers are managed memory and every CUDA launch ends in
   cuCtxSynchronize, so the host write between launches is safe."
  (when (member *ad-runtime* '(:l0 :cuda))
    (dolist (entry *vad-global-scratch-allocs*)
      (unless (member entry *vad-global-scratch-zeroed* :test #'eq)
        (let ((buf (car entry)) (bytes (cdr entry)))
          (dotimes (i bytes)
            (setf (cffi:mem-aref buf :uint8 i) 0)))
        (push entry *vad-global-scratch-zeroed*)))))

(defun %vad-free-global-scratch (context)
  "Frees the device allocations made for :global implicit scratch params."
  (when (eq *ad-runtime* :l0)
    (dolist (entry *vad-global-scratch-allocs*)
      (ignore-errors (ze-mem-free context (car entry)))))
  (when (eq *ad-runtime* :cuda)
    (dolist (entry *vad-global-scratch-allocs*)
      (ignore-errors (cu-free (car entry)))))
  (setf *vad-global-scratch-allocs* nil
        *vad-global-scratch-zeroed* nil))


;;; ======================================================================
;;; === Runtime init / shutdown / per-object release =====================
;;; ======================================================================
;;;
;;; The grad-buffer allocation, context+queue lifecycle, and per-object
;;; release calls used to be inlined into VERIFY-AUTODIFF as raw cl-*
;;; calls.  They are now lifted to runtime-aware wrappers so the body
;;; is runtime-agnostic top-to-bottom.

(defun runtime-init ()
  ;; BUG 084 follow-up: drop any :global scratch pointers left over from a previous pass before
  ;; allocating new ones.  runtime-shutdown clears this list and IS unwind-protected, so normally
  ;; it is already empty -- but %vad-zero-global-scratch writes through every pointer in it on
  ;; EVERY launch, so a single skipped shutdown would turn stale freed pointers into a
  ;; segfault rather than an error.  Cheap insurance against a failure mode that cannot be
  ;; debugged from its symptom.  Nothing leaks: the allocations died with their context.
  (setf *vad-global-scratch-allocs* nil)
  "Initialise the active runtime (per *AD-RUNTIME*) and return
   (values context queue).  For :opencl, both are OpenCL handles.  For
   :l0, CONTEXT is a ze_context_handle_t and QUEUE is NIL (L0 launches
   create transient command queues); *AD-DEVICE* and *AD-CONTEXT* are
   also bound for L0 helpers to read.  For :cuda, CONTEXT is a CUcontext
   and QUEUE is NIL (launches go to the null stream); *CUDA-AD-DEVICE*
   holds the CUdevice ordinal."
  (ecase *ad-runtime*
    (:opencl
     (cffi:with-foreign-objects ((platforms :pointer 1)
                                 (devices :pointer 1))
       (check-cl (cl-get-platform-ids 1 platforms (cffi:null-pointer)))
       (let ((platform (cffi:mem-aref platforms :pointer 0)))
         (check-cl (cl-get-device-ids platform +CL-DEVICE-TYPE-GPU+ 1 devices (cffi:null-pointer)))
         (let ((device (cffi:mem-aref devices :pointer 0)))
           (cffi:with-foreign-object (err :int)
             (let ((ctx (cl-create-context (cffi:null-pointer) 1
                                           (cffi:foreign-alloc :pointer :initial-element device)
                                           (cffi:null-pointer) (cffi:null-pointer) err)))
               (check-cl (cffi:mem-ref err :int))
               (let ((q (cl-create-command-queue ctx device 0 err)))
                 (check-cl (cffi:mem-ref err :int))
                 (values ctx q))))))))
    (:l0
     (check-ze (ze-init +ZE-INIT-FLAG-GPU-ONLY+))
     (cffi:with-foreign-objects ((n-drv :uint32) (drv :pointer)
                                 (n-dev :uint32) (dev :pointer)
                                 (ctx-out :pointer))
       (setf (cffi:mem-ref n-drv :uint32) 0)
       (check-ze (ze-driver-get n-drv (cffi:null-pointer)))
       (when (zerop (cffi:mem-ref n-drv :uint32))
         (error "RUNTIME-INIT: no L0 drivers found"))
       (setf (cffi:mem-ref n-drv :uint32) 1)
       (check-ze (ze-driver-get n-drv drv))
       (let ((driver (cffi:mem-ref drv :pointer)))
         (setf (cffi:mem-ref n-dev :uint32) 0)
         (check-ze (ze-device-get driver n-dev (cffi:null-pointer)))
         (when (zerop (cffi:mem-ref n-dev :uint32))
           (error "RUNTIME-INIT: no L0 devices found"))
         (setf (cffi:mem-ref n-dev :uint32) 1)
         (check-ze (ze-device-get driver n-dev dev))
         (let ((device (cffi:mem-ref dev :pointer))
               (ctx-desc (l0-make-zeroed-struct 'ze-context-desc)))
           (unwind-protect
               (progn
                (setf (cffi:foreign-slot-value ctx-desc '(:struct ze-context-desc) 'stype)
                      +ZE-STYPE-CONTEXT-DESC+)
                (check-ze (ze-context-create driver ctx-desc ctx-out))
                (let ((ctx (cffi:mem-ref ctx-out :pointer)))
                  (setf *ad-device* device
                        *ad-context* ctx)
                  (values ctx nil)))
             (cffi:foreign-free ctx-desc))))))
    (:cuda
     (check-cu (cu-init 0))
     (cffi:with-foreign-objects ((dev :int) (ctx-out :pointer))
       (check-cu (cu-device-get dev 0))
       (let ((device (cffi:mem-ref dev :int)))
         (check-cu (cu-ctx-create ctx-out 0 device))
         (setf *cuda-ad-device* device)
         (values (cffi:mem-ref ctx-out :pointer) nil))))))

(defun runtime-shutdown (context queue)
  "Tear down the runtime handles returned by RUNTIME-INIT."
  (ecase *ad-runtime*
    (:opencl
     (when queue   (cl-release-command-queue queue))
     (when context (cl-release-context context)))
    (:l0
     ;; BUG 084: free any :global implicit-scratch allocations BEFORE the context goes.
     (%vad-free-global-scratch context)
     (when context (ze-context-destroy context))
     (setf *ad-device* nil
           *ad-context* nil))
    (:cuda
     ;; Endeavour 228: free the :global implicit-scratch allocations before the context goes.
     (%vad-free-global-scratch context)
     (when context (cu-ctx-destroy context))
     (setf *cuda-ad-device* nil))))

(defun runtime-create-grad-buffer (context bytes)
  "Allocate a grad-output buffer of BYTES bytes (cl_mem under :opencl,
   USM-shared ptr under :l0, managed ptr under :cuda)."
  (ecase *ad-runtime*
    (:opencl
     (cffi:with-foreign-object (err :int)
       (let ((buf (cl-create-buffer context +CL-MEM-READ-WRITE+
                                    bytes (cffi:null-pointer) err)))
         (check-cl (cffi:mem-ref err :int))
         buf)))
    (:l0
     (l0-alloc-shared context bytes 8))
    (:cuda
     (cu-alloc-managed bytes 8))))

(defun runtime-release-buffer (context buffer)
  (ecase *ad-runtime*
    (:opencl (cl-release-mem-object buffer))
    (:l0     (ze-mem-free context buffer))
    (:cuda   (cu-free buffer))))

(defun runtime-release-kernel (kernel)
  (ecase *ad-runtime*
    (:opencl (cl-release-kernel kernel))
    (:l0     (ze-kernel-destroy kernel))
    (:cuda   (cuda-release-kernel kernel))))

(defun runtime-release-program (program)
  "Release a program (OpenCL) / module (L0 / CUDA)."
  (ecase *ad-runtime*
    (:opencl (cl-release-program program))
    (:l0     (ze-module-destroy program))
    (:cuda   (cu-module-unload program))))

;;; ======================================================================
;;; === Runtime availability + selection =================================
;;; ======================================================================

(defun ad-runtime-available-p (runtime)
  "T when RUNTIME can actually run a kernel on this machine.  Each check
   is guarded so a missing driver reports NIL rather than signalling."
  (ecase runtime
    (:l0     (l0-available-p))
    (:cuda   (cuda-available-p))
    (:opencl (and *opencl-library-loaded*
                  (ignore-errors
                   (cffi:with-foreign-object (n :uint)
                     (and (= +CL-SUCCESS+
                             (cl-get-platform-ids 0 (cffi:null-pointer) n))
                          (> (cffi:mem-ref n :uint) 0))))))))

(defvar *ad-auto-runtimes* '(:l0 :opencl)
  "Runtimes a BARE `VERIFY-AUTODIFF:` directive may auto-select, in order.

   :cuda is deliberately NOT here.  Endeavor 147 first let auto-selection
   reach for whatever the machine had, and measured why that is wrong: on
   the H100 pod, `145/18-ring-staged-vjp-bmg` -- an Intel spec, named -bmg,
   carrying a BMG hardware profile and its MMA fragment shape -- was picked
   up by the CUDA runtime and died on a kernel-parameter mismatch.  It was
   right to fail, and it would have been worse to pass.

   So a spec runs on CUDA only when it SAYS so, via VERIFY-AUTODIFF[CUDA]:.
   That keeps the bare directive's historical meaning exactly (SPIR-V
   runtimes) while the pinned form opens the NVIDIA path.  Giving the
   existing corpus NVIDIA twins is then a deliberate per-spec sweep -- which
   is the honest shape of that work anyway, since a vendor-specific kernel
   needs a vendor-appropriate profile and shape, not just a second runtime.")

(defun ad-select-runtime (&optional preferred)
  "Choose the on-metal runtime for a VERIFY-AUTODIFF run.

   PREFERRED (:l0 / :cuda / :opencl) PINS a runtime: it is returned when
   available and NIL otherwise, so a spec that names a backend SKIPs
   rather than silently verifying somewhere else.  With no preference,
   picks the first available of *AD-AUTO-RUNTIMES* -- see that variable for
   why :cuda requires an explicit pin.

   Returns the runtime keyword, or NIL if nothing usable is present."
  (if preferred
      (and (ad-runtime-available-p preferred) preferred)
      (find-if #'ad-runtime-available-p *ad-auto-runtimes*)))


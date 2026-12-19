;; tests/test-ptx-target-machine.lisp
;;
;; BUG 211: two compiles in one process gave different PTX.
;;
;; initialize-compiler calls (cffi:use-foreign-library libllvm), and SBCL closes and reopens an
;; already-loaded library -- LLVM-C.dll really reloads, with an EMPTY target registry.  A Lisp-side
;; "NVPTX already registered" flag survived the reload, NVPTX was never registered again, and
;; %make-target-machine-for-module silently returned NULL: every compile after the first in a
;; process (the in-process spec runner, the compile API) ran O3 without NVPTX's tuning -- no
;; partial / runtime unrolling.  The CLI, one compile per process, never saw it.
;;
;; These tests reload the library exactly as initialize-compiler does (they do NOT call
;; initialize-compiler: that would clear compiler state the other unit tests rely on) and check
;; (1) a real NVPTX target machine still comes back, and (2) default<O3> of a small NVPTX loop is
;; the same text before and after the reload -- and IS runtime-unrolled, the tuning that was lost.

(in-package :crisp.tests)

(defparameter *211-loop-ir*
  "target triple = \"nvptx64-nvidia-cuda\"

define void @sum(ptr addrspace(1) %a, ptr addrspace(1) %out, i32 %n) {
entry:
  %c = icmp sgt i32 %n, 0
  br i1 %c, label %loop, label %exit

loop:
  %i = phi i32 [ 0, %entry ], [ %i1, %loop ]
  %s = phi float [ 0.0, %entry ], [ %s1, %loop ]
  %p = getelementptr float, ptr addrspace(1) %a, i32 %i
  %v = load float, ptr addrspace(1) %p
  %s1 = fadd float %s, %v
  %i1 = add i32 %i, 1
  %d = icmp slt i32 %i1, %n
  br i1 %d, label %loop, label %exit

exit:
  %r = phi float [ 0.0, %entry ], [ %s1, %loop ]
  store float %r, ptr addrspace(1) %out
  ret void
}
"
  "BUG 211: a runtime-trip-count NVPTX loop.  With the NVPTX target machine, default<O3> runtime-unrolls
   it (blocks named *.unr*); with a NULL target machine it does not.")

(defun %211-reload-llvm ()
  "Reloads LLVM-C.dll the way initialize-compiler does (SBCL closes and reopens the library)."
  (cffi:use-foreign-library crisp.llvm-bindings::libllvm))

(defun %211-nvptx-tm-p ()
  "T when crisp.compiler::%make-target-machine-for-module gives a real target machine for an
   nvptx64-nvidia-cuda module.  Disposes what it makes."
  (let ((m (crisp.llvm-bindings::llvm-module-create "bug211")))
    (unwind-protect
         (progn
           (crisp.compiler::llvm-set-target m "nvptx64-nvidia-cuda")
           (let ((tm (crisp.compiler::%make-target-machine-for-module m)))
             (prog1 (not (cffi:null-pointer-p tm))
               (unless (cffi:null-pointer-p tm)
                 (crisp.llvm-bindings::llvm-dispose-target-machine tm)))))
      (crisp.llvm-bindings::llvm-dispose-module m))))

(defun %211-o3-of-loop ()
  "default<O3> (in-process, as compile-to-ptx runs it) of *211-loop-ir*, as text, without the
   ModuleID / source_filename lines (they name the temp file)."
  (uiop:with-temporary-file (:pathname in :type "ll" :keep nil)
    (uiop:with-temporary-file (:pathname out :type "ll" :keep nil)
      (with-open-file (s in :direction :output :if-exists :supersede)
        (write-string *211-loop-ir* s))
      (when (crisp.compiler::%run-opt-O3 in out)
        ;; drop the two lines that name the (per-call) temp file
        (format nil "~{~a~%~}"
                (remove-if (lambda (l) (or (eql 0 (search "; ModuleID" l)) (eql 0 (search "source_filename" l))))
                           (uiop:read-file-lines out)))))))

(define-test bug-211-nvptx-target-machine)

(define-test (bug-211-nvptx-target-machine survives-a-library-reload)
  (true (%211-nvptx-tm-p) "a fresh NVPTX target machine")
  (%211-reload-llvm)
  (true (%211-nvptx-tm-p) "an NVPTX target machine after LLVM-C is reloaded (initialize-compiler)")
  (%211-reload-llvm)
  (true (%211-nvptx-tm-p) "and after a second reload"))

(define-test (bug-211-nvptx-target-machine o3-is-the-same-after-a-reload)
  (let ((before (%211-o3-of-loop)))
    (%211-reload-llvm)
    (let ((after (%211-o3-of-loop)))
      (true before "O3 ran")
      (true (search ".unr" before) "the NVPTX loop is runtime-unrolled (NVPTX tuning live)")
      (is equal before after "O3 output identical across an LLVM-C reload"))))

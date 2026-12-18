;;; HOT-PATCH OVERLAY for CRISP.LLVM-BINDINGS
;;; ---------------------------------------------------------------------------
;;; INSTRUCTIONS:
;;; 1. Append new/fixed function definitions to the end of this file.
;;; 2. Add a comment referencing the original file (e.g. ;;; FROM: src/environment.lisp)
;;; 3. Do not modify the original file in src/ until cleanup time.

;;; EMPTY as of 2026-11-15 -- 0.5 folded LLVMGetDataLayoutStr / LLVMSetDataLayout into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-11-09 -- endeavour 210 folded LLVMCreateTypeAttribute into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-10-27 -- endeavour 195 folded LLVMSetAtomicSyncScopeID into src/llvm-bindings.lisp.

(in-package :crisp.llvm-bindings)

;;; FROM: src/llvm-bindings.lisp  (endeavour 225: compile-time constant tables -- fft!'s twiddles)
(defcfun ("LLVMConstArray2" llvm-const-array2) :pointer
  "A constant [LENGTH x ELEMENT-TYPE] array of the LENGTH constants at CONSTANT-VALS (an array of
   LLVMValueRef).  Endeavour 225: the initializer of a compile-time table."
  (element-type :pointer)
  (constant-vals :pointer)
  (length :uint64))

;;; FROM: src/llvm-bindings.lisp  (endeavour 225)
(defcfun ("LLVMSetGlobalConstant" llvm-set-global-constant) :void
  "Marks GLOBAL-VAR constant (IS-CONSTANT non-zero): its initializer never changes."
  (global-var :pointer)
  (is-constant :int))

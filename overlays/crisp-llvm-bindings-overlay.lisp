;;; HOT-PATCH OVERLAY for CRISP.LLVM-BINDINGS
;;; ---------------------------------------------------------------------------
;;; INSTRUCTIONS:
;;; 1. Append new/fixed function definitions to the end of this file.
;;; 2. Add a comment referencing the original file (e.g. ;;; FROM: src/environment.lisp)
;;; 3. Do not modify the original file in src/ until cleanup time.

;;; EMPTY as of 2027-01-01 -- endeavour 238 folded LLVMCreateTargetData / LLVMDisposeTargetData / LLVMABISizeOfType into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-12-19 -- endeavour 225 folded LLVMConstArray2 / LLVMSetGlobalConstant into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-11-15 -- 0.5 folded LLVMGetDataLayoutStr / LLVMSetDataLayout into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-11-09 -- endeavour 210 folded LLVMCreateTypeAttribute into src/llvm-bindings.lisp.
;;; EMPTY as of 2026-10-27 -- endeavour 195 folded LLVMSetAtomicSyncScopeID into src/llvm-bindings.lisp.

(in-package :crisp.llvm-bindings)

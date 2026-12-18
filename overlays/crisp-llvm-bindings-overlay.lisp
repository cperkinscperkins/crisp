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


;;; FROM: src/llvm-bindings.lisp  (BUG 210: walking a module to mark convergent functions / calls)
(defcfun ("LLVMIsDeclaration" llvm-is-declaration) :int
  "Non-zero if GLOBAL (a function) is only a declaration (no body).  BUG 210."
  (global :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMGetFirstBasicBlock" llvm-get-first-basic-block) :pointer
  "The first basic block of function FN (NULL if none).  BUG 210."
  (fn :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMGetNextBasicBlock" llvm-get-next-basic-block) :pointer
  "The basic block after BB in its function (NULL at the end).  BUG 210."
  (bb :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMGetNextInstruction" llvm-get-next-instruction) :pointer
  "The instruction after INST in its block (NULL at the end).  BUG 210."
  (inst :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMIsACallInst" llvm-is-a-call-inst) :pointer
  "VAL if it is a call instruction, else NULL.  BUG 210."
  (val :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMGetCalledValue" llvm-get-called-value) :pointer
  "The callee operand of call instruction INST (a function or inline asm).  BUG 210."
  (inst :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMIsAInlineAsm" llvm-is-a-inline-asm) :pointer
  "VAL if it is an inline-asm value, else NULL.  BUG 210."
  (val :pointer))

;;; FROM: src/llvm-bindings.lisp  (BUG 210)
(defcfun ("LLVMAddCallSiteAttribute" llvm-add-call-site-attribute) :void
  "Adds attribute ATTR at index IDX (~0u = function) of call instruction CALL.  BUG 210."
  (call :pointer) (idx :unsigned-int) (attr :pointer))

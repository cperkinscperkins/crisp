# Application Call Graph

This graph shows the hierarchy of internal function calls.
Entries without a package name are in :CRISP.COMPILER.
Nodes marked `[RECURSION]` indicate a cycle.
Nodes marked `[See above]` have been expanded previously in the document.

## Roots (Entry Points & Unused Functions)
- (MAIN) :CRISP.MAIN  main.lisp
- - (%MMA-PARSE-ARGS ARGS)  hoist-cuda/main.lisp
- - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp
- - (GENERATE-CUDA-LAUNCHER METACRISP-PATH)  hoist-cuda/main.lisp
- - - (EMIT-PREAMBLE STREAM METACRISP-PATH KERNEL-NAME OUTPUT-NAME)  hoist-cuda/main.lisp
- - - (EMIT-INCLUDES STREAM)  hoist-cuda/main.lisp
- - - (EMIT-TYPEDEFS STREAM ALIASES)  hoist-cuda/main.lisp
- - - (EMIT-CUDA-DVEC-OSTREAM-OPERATORS STREAM DVEC-TYPES)  hoist-cuda/main.lisp
- - - (EMIT-STRUCTS STREAM STRUCTS)  hoist-cuda/main.lisp
- - - - (EMIT-STRUCTS-BASE STREAM STRUCTS)  hoist-cuda/main.lisp
- - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - (EMIT-HELPERS STREAM)  hoist-cuda/main.lisp
- - - (EMIT-MAIN STREAM KERNEL-NAME PTX-PATH DECLARED-SIG ALIASES RECORDS &OPTIONAL DISPATCH-INFO COMPUTE-UNITS)  hoist-cuda/main.lisp
- - - - (%CUDA-DECLARED-WG-SIZE DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - (%EMIT-MAIN-BASE STREAM KERNEL-NAME PTX-PATH DECLARED-SIG ALIASES RECORDS &OPTIONAL DISPATCH-INFO COMPUTE-UNITS)  hoist-cuda/main.lisp
- - - - - (EMIT-CUDA-INIT STREAM)  hoist-cuda/main.lisp
- - - - - (EMIT-MODULE-LOADING STREAM PTX-PATH)  hoist-cuda/main.lisp
- - - - - - (%CUDA-EMIT-PTX-FILE-LOAD STREAM PTX-PATH)  hoist-cuda/main.lisp
- - - - - (EMIT-KERNEL-RESOURCE-REPORT STREAM)  hoist-cuda/main.lisp
- - - - - (EMIT-KERNEL-ARGS STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - - (EMIT-KERNEL-ARGS-BASE STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-SHARED-LAYOUT DECLARED-SIG ALIASES)  hoist-cuda/main.lisp
- - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp
- - - - - - - - (%CUDA-LOCAL-PARAM-BYTES PARAM PARAM-TYPE)  hoist-cuda/main.lisp
- - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp
- - - - - - - - - (%CUDA-SCRATCH-SYMBOLIC-SIZE-P SIZE-EXPR)  hoist-cuda/main.lisp
- - - - - - - - - (%CUDA-RESOLVE-SYMBOLIC-SIZE SIZE-EXPR PARAM-NAME)  hoist-cuda/main.lisp
- - - - - - - - - - (%CUDA-SCRATCH-WARP-SIZE)  hoist-cuda/main.lisp
- - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - (%CUDA-SHARED-TENSOR-OFFSET RUNNING)  hoist-cuda/main.lisp
- - - - - - - (%EMIT-KERNEL-ARGS-BASE STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - (%CUDA-EMIT-SOA-ARG STREAM PARAM PARAM-NAME ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - (%CUDA-EMIT-CELL-ARG STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR IS-LOCAL ALIASES ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp [See above]
- - - - - - - - (%CUDA-EMIT-LOCAL-SCRATCH-TENSOR-ARG STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - (%CUDA-SCRATCH-DIMS SIZE-EXPR RANK PARAM-NAME)  hoist-cuda/main.lisp
- - - - - - - - - - (%CUDA-SCRATCH-SYMBOLIC-SIZE-P SIZE-EXPR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - - (%CUDA-RESOLVE-SYMBOLIC-SIZE SIZE-EXPR PARAM-NAME)  hoist-cuda/main.lisp [See above]
- - - - - - - - - (%CUDA-SHARED-TENSOR-OFFSET RUNNING)  hoist-cuda/main.lisp [See above]
- - - - - - - - (%CUDA-EMIT-GLOBAL-SCRATCH-TENSOR-ARG STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - (%CUDA-NUM-WORKGROUPS-SIZE-P SIZE-EXPR)  hoist-cuda/main.lisp
- - - - - - - - - - (%CUDA-GLOBAL-SIZE-SIZE-P SIZE-EXPR)  hoist-cuda/main.lisp
- - - - - - - - - (%CUDA-EMIT-NUM-WORKGROUPS-SCRATCH-ARG STREAM PARAM-NAME PARAM-TYPE ARG-INDEX SIZE-EXPR)  hoist-cuda/main.lisp
- - - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - - (%CUDA-GLOBAL-SIZE-SIZE-P SIZE-EXPR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - (%CUDA-SCRATCH-DIMS SIZE-EXPR RANK PARAM-NAME)  hoist-cuda/main.lisp [See above]
- - - - - - - - (%CUDA-EMIT-TENSOR-ARG STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR ARG-INDEX DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - - - - - (%208-EMIT-MF-CODES-ARG STREAM PARAM-NAME MF ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - - (%208-MF-EPB MF)  hoist-cuda/main.lisp
- - - - - - - - - - (%208-EMIT-ARGS-TAIL STREAM NM PTR BYTES RANK STRIDES EXTENTS LENGTH)  hoist-cuda/main.lisp
- - - - - - - - - (%208-EMIT-MF-SCALES-ARG STREAM PARAM-NAME MF ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - - (%208-EMIT-ARGS-TAIL STREAM NM PTR BYTES RANK STRIDES EXTENTS LENGTH)  hoist-cuda/main.lisp [See above]
- - - - - - - - - (%CUDA-EMIT-TENSOR-ARG-BASE STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR ARG-INDEX DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - - - - - - (%HOIST-ELEM-TYPE-BYTES ELEM-STR)  hoist-cuda/main.lisp [See above]
- - - - - - - - - - (%208-MMA-16BIT-KIND ELEM-TYPE)  hoist-cuda/main.lisp
- - - - - - - - - - (%208-EMIT-16BIT-FILL STREAM TOTAL-ELEMS KIND MODULUS)  hoist-cuda/main.lisp
- - - - - - - - - - (%CUDA-MMA-INT-OFFSET ROLE ELEM-STR)  hoist-cuda/main.lisp
- - - - - - - - (%CUDA-EMIT-STRUCT-ARG STREAM PARAM-NAME PARAM-TYPE ALIASES ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - (%FIND-STRUCT-DEF STRUCTS-SECTION NAME)  metadata-val.lisp
- - - - - - - - (%CUDA-EMIT-RECORD-ARG STREAM PARAM-NAME PARAM-TYPE RECORDS ALIASES ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - - (%RECORD-FIELD-ARGS STREAM MEMBERS VAR-PATH ARG-INDEX RECORDS ALIASES)  hoist-cuda/main.lisp
- - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - (%RECORD-FIELD-ARGS STREAM MEMBERS VAR-PATH ARG-INDEX RECORDS ALIASES)  hoist-cuda/main.lisp [RECURSION]
- - - - - - - - (%CUDA-EMIT-SCALAR-ARG STREAM PARAM-NAME PARAM-TYPE ARG-INDEX)  hoist-cuda/main.lisp
- - - - - - - - (%CUDA-EMIT-TENSOR-MAP-ENCODE STREAM PARAM)  hoist-cuda/main.lisp
- - - - - - - - - (%CUDA-EMIT-TENSOR-MAP-ENCODE-BASE STREAM PARAM)  hoist-cuda/main.lisp
- - - - - - - - - - (%CUDA-TENSOR-MAP-DATA-TYPE ELEM-TYPE)  hoist-cuda/main.lisp
- - - - - - - - - (%208-REPLACE-ALL STRING OLD NEW)  hoist-cuda/main.lisp
- - - - - (COMPUTE-TOTAL-SHARED-BYTES DECLARED-SIG ALIASES)  hoist-cuda/main.lisp
- - - - - - (%CUDA-SHARED-LAYOUT DECLARED-SIG ALIASES)  hoist-cuda/main.lisp [See above]
- - - - - (EMIT-LAUNCH STREAM DISPATCH-INFO SHARED-BYTES &OPTIONAL COMPUTE-UNITS KERNEL-NAME)  hoist-cuda/main.lisp
- - - - - - (%EMIT-LAUNCH-BASE STREAM DISPATCH-INFO SHARED-BYTES &OPTIONAL COMPUTE-UNITS)  hoist-cuda/main.lisp
- - - - - - - (%DERIVE-FROM-IS-TENSOR-P RAW)  hoist-cuda/main.lisp
- - - - - - - (%NORMALIZE-DERIVE-FROM RAW)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-TILE-GRID STREAM DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE CAN-STRIDE)  hoist-cuda/main.lisp
- - - - - - - - (%CUDA-TENSOR-EXTENT-CPP-VAR SYM K)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-STRIDED-GRID STREAM BLOCK-X BLOCK-Y OCCUPANCY DERIVE-FROM DERIVE-FROM-IS-TENSOR SHARED-BYTES COMPUTE-UNITS &OPTIONAL (BLOCK-Z
                                                                                                                                                1))  hoist-cuda/main.lisp
- - - - - - - - (%TENSOR-LENGTH-CPP-VAR SYM)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-FIXED-GRID STREAM SET-TO BLOCK-X)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-EXACT-GRID STREAM DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE BLOCK-X BLOCK-Y &OPTIONAL (BLOCK-Z
                                                                                                                    1))  hoist-cuda/main.lisp
- - - - - - - - (%TENSOR-LENGTH-CPP-VAR SYM)  hoist-cuda/main.lisp [See above]
- - - - - - - (%CUDA-EMIT-ONE-THREAD-PER-GRID STREAM DERIVE-FROM BLOCK-X)  hoist-cuda/main.lisp
- - - - - - - - (%TENSOR-LENGTH-CPP-VAR SYM)  hoist-cuda/main.lisp [See above]
- - - - - - - (%CUDA-EMIT-DIMS-GRID STREAM SET-TO DERIVE-FROM BLOCK-X BLOCK-Y &OPTIONAL (BLOCK-Z
                                                                                         1))  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-LAUNCH-LAMBDA STREAM BLOCK-X BLOCK-Y SHARED-BYTES &OPTIONAL (BLOCK-Z
                                                                                       1))  hoist-cuda/main.lisp
- - - - - - (%CUDA-CLUSTER-GRID-FIXUP-STRING DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - - (EMIT-READBACK STREAM ALLOCATIONS)  hoist-cuda/main.lisp
- - - - - - (%193-CUDA-EMIT-LOG-REPORT STREAM)  hoist-cuda/main.lisp
- - - - - - (%193-CUDA-EMIT-DIE-REPORT STREAM)  hoist-cuda/main.lisp
- - - - - - (%CUDA-PRINT-PREFIX ELEM-TYPE)  hoist-cuda/main.lisp
- - - - - - (%CUDA-EMIT-MMA-REFERENCE STREAM ALLOCATIONS)  hoist-cuda/main.lisp
- - - - - - - (%CUDA-EMIT-MMA-REFERENCE-BASE STREAM ALLOCATIONS)  hoist-cuda/main.lisp
- - - - - - - - (%208-EMIT-16BIT-DECODER STREAM KIND)  hoist-cuda/main.lisp
- - - - - - - - (%208-EMIT-16BIT-DECODER-NAMED STREAM KIND NAME)  hoist-cuda/main.lisp
- - - - - - - (%208-EMIT-MF-DECODERS STREAM)  hoist-cuda/main.lisp
- - - - - - - (%208-MF-ELEM-EXPR ALLOC ROW COL)  hoist-cuda/main.lisp
- - - - - - - - (%208-MF-EPB MF)  hoist-cuda/main.lisp [See above]
- - - (%CUDA-HK-REWRITE TEXT DISPATCH-INFO)  hoist-cuda/main.lisp
- - - - (%CUDA-HK-LAUNCH-CHECK-BLOCK N-PARAMS BLOCK SHARED-BYTES)  hoist-cuda/main.lisp
- - - - (%CUDA-HK-BLOCK-DIMS DISPATCH-INFO)  hoist-cuda/main.lisp
- - (%EXPAND-LINK-BITCODE-FLAGS ARGS) :CRISP.MAIN  main.lisp
- - (SERVE-MAIN) :CRISP.MAIN  api.lisp
- - - (%PROTO-WRITE-RECORD STREAM TAG PAYLOAD) :CRISP.MAIN  api.lisp
- - - - (%PROTO-OCTETS PAYLOAD) :CRISP.MAIN  api.lisp
- - - - - (%PROTO-OCTETS PAYLOAD) :CRISP.MAIN  api.lisp [RECURSION]
- - - (SERVE-REQUESTS IN OUT) :CRISP.MAIN  api.lisp
- - - - (%PROTO-READ-REQUEST STREAM) :CRISP.MAIN  api.lisp
- - - - - (%PROTO-READ-RECORD STREAM) :CRISP.MAIN  api.lisp
- - - - (%PROTO-WRITE-RESULT STREAM RESULT) :CRISP.MAIN  api.lisp
- - - - - (%PROTO-WRITE-RECORD STREAM TAG PAYLOAD) :CRISP.MAIN  api.lisp [See above]
- - - - (%API-DIAGNOSTIC SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0)) :CRISP.MAIN  api.lisp
- - - - (COMPILE-SOURCES SOURCES &KEY (TARGET spv) FLAGS) :CRISP.MAIN  api.lisp
- - - - - (%API-PARSE-TARGET TARGET) :CRISP.MAIN  api.lisp
- - - - - (%API-DIAGNOSTIC SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0)) :CRISP.MAIN  api.lisp [See above]
- - - - - (%API-PARSE-FLAGS FLAGS) :CRISP.MAIN  api.lisp
- - - - - (%API-MAKE-TEMP-DIR) :CRISP.MAIN  api.lisp
- - - - - (%API-WRITE-SOURCES SOURCES DIR) :CRISP.MAIN  api.lisp
- - - - - (%API-COMPILE-IN-DIR FILES NAMES SETTINGS BACKEND) :CRISP.MAIN  api.lisp
- - - - - - (%API-VIRTUAL-NAME PATHNAME NAMES) :CRISP.MAIN  api.lisp
- - - - - - (INITIALIZE-COMPILER &KEY (LOG-LEVEL OFF) (RUNTIME-CHECKS NIL) (DIFFERENTIATE
                                                                            NIL) (MATH-PRECISION
                                                                                  IEEE) (FORCE-MATH-PRECISION
                                                                                         NIL) (DENORMAL-HANDLING
                                                                                               PRESERVE) (HARDWARE-PROFILE
                                                                                                          NIL) (LOGGING-OUTPUT
                                                                                                                NIL) (LOGGING-SIZE
                                                                                                                      NIL))  compiler.lisp
- - - - - - - (%194-CLEAR-SUMMARIES)  analysis/core.lisp
- - - - - - - (%230-RESET-PARAMETERS)  reader.lisp
- - - - - - - (%DROP-TERMINAL-IO-LOG-APPENDER)  compiler.lisp
- - - - - - - (%RESET-GENSYM-COUNTER)  compiler.lisp
- - - - - - - (INITIALIZE-CRISP-TYPES)  types/registry.lisp
- - - - - - - (INITIALIZE-TYPE-HIERARCHY)  types/hierarchy.lisp
- - - - - - - (INITIALIZE-EXPRESSION-ANALYZERS)  analysis/core.lisp
- - - - - - - - (REGISTER-OPS-ANALYZERS)  analysis/ops.lisp
- - - - - - - - - (DEF-EXPRESSION-ANALYZER OPERATOR HANDLER-FN)  types/registry.lisp
- - - - - - - - - (%185-REGISTER-MATH-OP-ANALYZERS)  analysis/ops.lisp
- - - - - - - - - - (%REGISTER-ACCUM-ANALYZERS)  analysis/ops.lisp
- - - - - - - - - (REGISTER-195-ATOMIC-ACCESS-ANALYZERS)  analysis/ops.lisp
- - - - - - - - - - (DEF-EXPRESSION-ANALYZER OPERATOR HANDLER-FN)  types/registry.lisp [See above]
- - - - - - - - - (REGISTER-BOOL-ANALYZERS)  analysis/ops.lisp
- - - - - - - - - (REGISTER-228-SCAN-ANALYZERS)  analysis/ops.lisp
- - - - - - - - (REGISTER-CONTROL-ANALYZERS)  analysis/control.lisp
- - - - - - - - - (DEF-EXPRESSION-ANALYZER OPERATOR HANDLER-FN)  types/registry.lisp [See above]
- - - - - - - - - (REGISTER-LOOP-VARIANT-ANALYZERS)  analysis/control.lisp
- - - - - - - - - (REGISTER-WARP-BUILTINS)  analysis/core.lisp
- - - - - - - - - - (%ANALYZE-GPU-BUILTIN BUILTIN-KW NAME-STR EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - - - - - - - (%WARP-SPEC-CHECK-SYNC BUILTIN-KW NAME-STR LOCATION)  analysis/control.lisp
- - - - - - - - - - - - (%194-NOTE KIND NAME LOCATION &OPTIONAL NESTED)  analysis/control.lisp
- - - - - - - - - - - - (%194-COLLECTIVE-REFUSAL NAME LOCATION)  analysis/control.lisp
- - - - - - - - - - - - (%194-BARRIER-REFUSAL NAME-STR SCOPE-WORD LOCATION)  analysis/control.lisp
- - - - - - - - - - - (%GPU-BUILTIN-INFO BUILTIN-KW)  analysis/core.lisp
- - - - - - - - - (%RFL-WRAP-STRIDE-ANALYZER NAME ANALYZER)  analysis/control.lisp
- - - - - - - - - - (%RFL-FREE-IN-FORMS-P FORMS)  analysis/control.lisp
- - - - - - - - - - - (%RFL-HEAD-NAME FORM)  analysis/control.lisp
- - - - - - - - - (REGISTER-197-PAIR-STORE-ANALYZERS)  analysis/control.lisp
- - - - - - - - (REGISTER-STRUCT-ANALYZERS)  analysis/structs.lisp
- - - - - - - - - (DEF-EXPRESSION-ANALYZER OPERATOR HANDLER-FN)  types/registry.lisp [See above]
- - - - - - - - (REGISTER-MMA-ANALYZERS)  mma.lisp
- - - - - - - - (REGISTER-238-COMPILE-TIME-ANALYZERS)  analysis/compile-time.lisp
- - - - - - - - - (%238-RESET-OUTPUT)  analysis/compile-time.lisp
- - - - - - - - - (%240-RESET)  analysis/compile-time.lisp
- - - - - - - - (%ANALYZE-GPU-BUILTIN BUILTIN-KW NAME-STR EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - - - (INITIALIZE-ADVISEMENTS) :CRISP.UTILS  utils.lisp
- - - - - - - - (ADVISE-FUNCTION FN-SYMBOL) :CRISP.UTILS  utils.lisp
- - - - - - - (REGISTER-BUILTINS)  compiler.lisp
- - - - - - - - (REGISTER-TEMPLATE NAME PARAMS CONSTRAINTS BODY SIGNATURE)  templates.lisp
- - - - - - - - (%222-REGISTER-SOA-VECTOR-RECORD)  compiler.lisp
- - - - - - - - - (REGISTER-TEMPLATE NAME PARAMS CONSTRAINTS BODY SIGNATURE)  templates.lisp [See above]
- - - - - - - (REGISTER-MMA-TYPES)  mma.lisp
- - - - - - - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY
                                                                    STRUCT))  structs.lisp
- - - - - - - - - (%CANONICALIZE-RECORD-HANDLE-MEMBERS MEMBERS)  structs.lisp
- - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp
- - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp
- - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - (%240-ENTRY NAME)  analysis/compile-time.lisp
- - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp
- - - - - - - - - - - - - (%240-ENTRY NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - (%240-RESOLVE-TYPE ENTRY SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp
- - - - - - - - - - - - - - (%240-CALL ENTRY FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - (%CT-EVAL-SYMBOL SYM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - (%CT-LOOKUP-VAR SYM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp
- - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%PARSE-CT-LITERAL VALUE)  macros.lisp
- - - - - - - - - - - - - - - - - (%CT-TYPE-SPEC-OF FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%240-SUBSTITUTE-LOCALS FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (%240-SUBSTITUTE-LOCALS FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp
- - - - - - - - - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - (%TYPE-ACCESSOR-FORM-P SPEC)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - (VALID-BASIC-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - (VALID-FUNCTION-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - (EXCLUDED-TEMPLATE-BASE-TYPE-P BASE-TYPE)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - (VALID-BASIC-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - (%VALIDATE-TEMPLATE-INSTANTIATION BASE-TYPE TEMPLATE-ARGS)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - (%186-PARAM-TOKENS MANGLED-PARAM)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - (%INSTANTIATE-TEMPLATE-IF-NEEDED BASE-TYPE TEMPLATE-ARGS MANGLED-NAME)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - (%224-WRAPPER-HAS-CT-PARAMS-P FORM)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - (VISIT-TOPLEVEL-FORM FORM LOCATION VISITOR-FN)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (%208-REWRITE-BLOCK-KERNEL FORM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%208-PARSE-SCALE-LAYOUTS NAME PARAMS BODY)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-PARAM-NAMES PARAMS)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TREE-HAS-BLOCK-SCRATCH-P FORM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-INFO ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CANONICAL-ELEM ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TYPE-ACCESSOR-FORM-P SPEC)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (MICROFLOAT-BLOCK-P TYPE)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TREE-HAS-BLOCK-SCRATCH-P FORM)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%208-RW-LIST LIST TILES)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-RW FORM TILES)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-BINDING B)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-STEP INFO)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-RW-LIST LIST TILES)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ACC-BINDING-ELEM B)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-TILE-REF FORM TILES)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-CHECK-BLOCK-ACCUMULATE FORM EA EB TILES)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BLOCK-STEP INFO)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-RW-LIST LIST TILES)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - (%220-INSTANTIATE-DECLARED-HANDLE-TYPES FORM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%220-STORAGE-HANDLE-SPEC-P SPEC)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%220-TEMPLATED-ALIAS-APPLICATION-P SPEC)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%220-TEMPLATE-ALIAS-APPLICATION-P SPEC)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%220-TEMPLATE-ALIAS-APPLICATION-P SPEC)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%220-CHECK-TEMPLATE-ALIAS-ARITY SPEC FORM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - (VISIT-TOPLEVEL-FORM-BASE FORM LOCATION VISITOR-FN)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%PROCESS-DECLAIM FORM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (VISIT-TOPLEVEL-FORM FORM LOCATION VISITOR-FN)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-DEF-FUNCTION FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-FUNCTION-SIGNATURE FORM LOCATION)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%240-REFUSE-FUNCTION-NAME-CLASH FORM LOCATION)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%240-ENTRY NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%240-KIND-NAME KIND)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%224-INSTANTIATE-SIGNATURE-STRUCTS FORM)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-BASIC-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-ENSURE-STRUCT-INSTANCE TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-INSTANCE-MANGLED-STRING HEAD PARAMS)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-INSTANCE-MANGLED-STRING HEAD PARAMS)  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-SIGNATURE-TYPE-FORMS FORM)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%REFUSE-OPERATOR-DEFINITION FORM LOCATION)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%DECLARED-REDUCTION-VJP FORM)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-FUNCTION-DECLARATIONS PARAMS DECLARATIONS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-RETURN-TYPE-FROM-SPEC FN-SPEC)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-RETURN-TYPE-FROM-LIST DECLARATIONS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-ENVIRONMENT-FROM-SPEC PARAMS FN-SPEC)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-ENVIRONMENT-FROM-LIST PARAMS DECLARATIONS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-PARAMETERIZED-BRAND-IN-ENV BRAND-SPEC ENV)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-BRAND-FOR-OWNER BRAND-NAME OWNER-TYPE)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-OWNER-TYPE-TO-MANGLED TYPE-SPEC)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (VALIDATE-DEPENDENT-BRAND-TYPES DECLARE-FORMS ENV)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-BRAND-FOR-OWNER BRAND-NAME OWNER-TYPE)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-GENERIC-FUNCTION NAME PARAMS ENV RETURN-TYPES DECLARE-FORMS EXTRACTED-DEFAULTS KEY-IDX BODY LOCATION)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-STANDARD-FUNCTION NAME ENV RETURN-TYPES DECLARE-FORMS LOCATION)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%FIND-ENTRY-POINT-DECLARATION DECLARE-FORMS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALIDATE-KERNEL-RETURN-TYPE RETURN-TYPES)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-FUNCTION-DECLARATIONS PARAMS DECLARATIONS)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - (%176-GENERIC-SKIP-SCRATCH NAME BODY)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (SINGLE-PASS-MODE-P)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FOR-CARRIERS NAME BODY)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (SINGLE-PASS-MODE-P)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-SP-PRESCAN-TEMPLATES CALLEES)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-SP-TEMPLATE-SCANNED-P NAME)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-CALLABLE-TEMPLATE-BODY-P BODY)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-SP-PRESCAN-TEMPLATES CALLEES)  environment.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-PEEK-CALLEES NAME FORMS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (WITH-PEEK-SCRATCH-COUNTER &BODY BODY)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SHALLOW-ANALYZE-BODY FORMS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FORM (FORM
                                                                        CONS))  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-OPERATOR (OP
                                                                              (EQL
                                                                               '%SOA-OVER-SCRATCH)) ARGS)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMTS-SCAN-SECTIONS ARGS)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FORM (FORM
                                                                              CONS))  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMTS-SPLIT-SECTIONS BODY &OPTIONAL LOCATION)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMTS-SECTION-ERROR MESSAGE LOCATION)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FORM (FORM
                                                                            CONS))  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCAN-REGISTER-TMA-DESCRIPTOR ARGS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ASYNC-BARRIER-MODE-OF BARRIER-FORM)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-VIA-TMA-P KEYS)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-SCAN-REGISTER-TMA-STORE ARGS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%QINT-NARROWING-TARGET OP)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-CONVERT-ELEMENT CONVERT)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-TYPE-SYMBOL NAME)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-DESCRIPTOR-NAME DEST FN)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-STAGE-NAME FN)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCRATCH-TENSOR-CANONICAL-SPEC OP ARGS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCRATCH-TENSOR-CANONICAL-SPEC-BASE OP ARGS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOOL-TYPE-P TYPE)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-SOA-VECTOR-TYPE-SPECIFIER ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BARE-STORAGE-HANDLE-VALUE-ERROR ITEM SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-SOA-VECTOR-ELEMENT ELEMENT-TYPE SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%225-ENSURE-TEMPLATE-STRUCT-INSTANTIATED TYPE)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TEMPLATE-STRUCT-TYPE-SPEC-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-TEMPLATE-ROBUST NAME)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-TEMPLATE-ARGS TOKENS PACKAGE)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNMANGLED-SYMBOL TOKEN-STR PACKAGE)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-N-ARGS TOKENS N PACKAGE)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-ONE-ARG TOKENS PACKAGE)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNMANGLED-SYMBOL TOKEN-STR PACKAGE)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-N-ARGS TOKENS N PACKAGE)  mangling.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-N-ARGS TOKENS N PACKAGE)  mangling.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RECONSTRUCT-TEMPLATE-ARGS TOKENS PACKAGE)  mangling.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TEMPLATE-STRUCT-NAME TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-TEMPLATE-INSTANTIATION NAME EXPLICIT-ARG-TYPES COMPILER-CALLBACK)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TEMPLATE-NAME NAME)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TRY-INFER-TEMPLATE-TYPES NAME ARGUMENT-TYPES)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INFER-FROM-SINGLE-TEMPLATE TMPL ARGUMENT-TYPES)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNWRAP-FUNCTION-SIGNATURE RAW-SIG)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-TEMPLATE-ARG RAW-SIG-TYPE ARG-TYPE INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (NORMALIZE-TEMPLATE-SIG-TYPE TYPE)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CANONICAL-TEMPLATE-SIG SIG)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-SOA-VECTOR-TYPE-SPECIFIER ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-FUNCTION-SIGNATURE PATTERN-SIG CONCRETE-SIG INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-TEMPLATE-ARG RAW-SIG-TYPE ARG-TYPE INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-LIST-STRUCTURE SIG-LIST ARG-LIST INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-TEMPLATE-ARG RAW-SIG-TYPE ARG-TYPE INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (STRIP-KEYWORD-LABELS TYPE-LIST TEMPLATE-PARAMS)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MATCH-TEMPLATE-ARG RAW-SIG-TYPE ARG-TYPE INFERENCE-MAP TEMPLATE-PARAMS)  templates.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHOULD-INSTANTIATE-TEMPLATE KEY STATUS IS-COMPILING)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INSTANTIATE-TEMPLATE NAME-OR-TMPL CONCRETE-TYPES &OPTIONAL OVERRIDE-NAME)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALIDATE-TEMPLATE-ARG ARG TYPE NAME)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INSTANTIATE-STRUCTURE-TEMPLATE NAME BODY SUBSTITUTIONS CONCRETE-TYPES)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DISPATCH-INCOMPLETE-TEMPLATE TEMPLATE-NAME ALL-ARGS)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INSTANTIATE-CALLABLE-TEMPLATE NAME BODY SUBSTITUTIONS OVERRIDE-NAME)  templates.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-WRAPPER-HAS-CT-PARAMS-P FORM)  templates.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-TYPE-ENTRY TYPE)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-SOA-VECTOR-MEMBERS STRUCT-NAME SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-CLASSIFY-MEMBER TYPE)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-TYPE-ENTRY TYPE)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BRAND &REST ARGS)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-VECTOR-TYPE-SPECIFIER ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CACHE-HINT VALUE SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CACHE-INTENT-KEYWORD X)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BARE-STORAGE-HANDLE-VALUE-ERROR ITEM SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-CACHE-HINT-ADDRESS-SPACE HINT ADDR SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-MATRIX-TYPE-SPECIFIER ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CACHE-HINT VALUE SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BARE-STORAGE-HANDLE-VALUE-ERROR ITEM SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-CACHE-HINT-ADDRESS-SPACE HINT ADDR SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-TENSOR-TYPE-SPECIFIER BASE ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CACHE-HINT VALUE SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-CACHE-HINT-ADDRESS-SPACE HINT ADDR SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXPAND-CELL-TYPE-SPECIFIER BASE ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CACHE-HINT VALUE SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-CACHE-HINT-ADDRESS-SPACE HINT ADDR SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-SCRATCH-ADDRESS-SPACE ARGS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-TYPE-SYMBOL NAME)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-OPERATOR (OP
                                                                                (EQL
                                                                                 '%SOA-OVER-SCRATCH)) ARGS)  analysis/ops.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-ASYNC-BARRIER-MODE-SCAN ARGS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SUPPORTS-BLOCK-P ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-VENDOR ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-HAS-PREFIX-P ARCH PREFIX)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-NAME-STRING ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SM-NUMBER ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-HAS-PREFIX-P ARCH PREFIX)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-NAME-STRING ARCH)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVED-TARGET-ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-SCRATCH-TENSOR-IMPLICIT OP ARGS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCRATCH-TENSOR-CANONICAL-SPEC OP ARGS)  analysis/structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-SCRATCH-SIZE-EXPR OP ARGS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%FOLD-SCRATCH-SIZE-EXPR X)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FORM (FORM
                                                                          CONS))  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (SHALLOW-ANALYZE-BODY FORMS)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%234-PEEK-CALLEES NAME FORMS)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (WITH-PEEK-SCRATCH-COUNTER &BODY BODY)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (SHALLOW-ANALYZE-BODY FORMS)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%SCAN-GENERIC-DEFAULT-SCRATCH FN-NAME)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCRATCH-ALLOCATION-FORM-P FORM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FORM (FORM CONS))  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%DEFAULT-SCRATCH-IMPLICIT-NAME FN-NAME PARAM-NAME)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (%COMPILE-STANDARD-FUNCTION FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-LLVM-IR SEMANTIC-FUNCTION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%KERNEL-MMA-LOWERING SEMANTIC-FUNCTION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-FUNCTION-PROTOTYPE SEMANTIC-FUNCTION MODULE DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%171-CHECK-KERNEL-NAME NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%171-LLVM-SYMBOL-NAME NAME)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (CREATE-LLVM-FUNCTION-TYPE MODULE RETURN-TYPES PARAM-NODES &OPTIONAL IS-ENTRY-POINT FN-NAME)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-TO-LLVM TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-TO-LLVM TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DERIVED-TYPE-ACTUAL-SYMBOL TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENCODE-ADDRESS-SPACE AS)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-TO-LLVM TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TEMPLATE-STRUCT-TYPE-SPEC-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TEMPLATE-STRUCT-NAME TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RECORD-BASE-FROM-LIST-FORM TYPE-SPEC)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-TO-LLVM TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-GLOBAL-STORAGE-HANDLE-P TYPE-SPEC)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENCODE-ADDRESS-SPACE AS)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VERIFY-PTX-ENTRY-EXPANDED-TYPES EXPANDED-TYPES FN-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-ENTRY-ILLEGAL-ADDRSPACE-P AS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-MAY-DIE-P NAME)  compiler.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-APPEND-FLAG-PARAM FN-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-EXISTING-FUNCTION EXISTING FN-NAME DI-BUILDER DI-COMPILE-UNIT FUNC CRISP-RETURN-TYPE PARAM-NODES LOCATION-MAP FN-LOC MODULE FN-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-DEBUG-INFO DI-BUILDER DI-COMPILE-UNIT FUNC FN-NAME FN-LOC RETURN-TYPE PARAM-NODES LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-OR-CREATE-DI-TYPE CRISP-TYPE DI-BUILDER DI-TYPE-CACHE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CREATE-NEW-FUNCTION FN-NAME FN-TYPE MODULE DI-BUILDER DI-COMPILE-UNIT CRISP-RETURN-TYPE PARAM-NODES LOCATION-MAP FN-LOC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-DEBUG-INFO DI-BUILDER DI-COMPILE-UNIT FUNC FN-NAME FN-LOC RETURN-TYPE PARAM-NODES LOCATION-MAP)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-OPENCL-KERNEL-METADATA FUNC SEMANTIC-FUNCTION MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-OPENCL-KERNEL-METADATA-BASE FUNC SEMANTIC-FUNCTION MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COMPUTE-KERNEL-CACHE-HINTS SEMANTIC-FUNCTION &OPTIONAL MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COLLECT-READONLY-TENSOR-PARAM-SYMS SEMANTIC-FUNCTION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CACHE-HINT-OF-TYPE TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CACHE-HINT VALUE SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%KERNEL-LLVM-NAME SEMANTIC-FUNCTION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%171-LLVM-SYMBOL-NAME NAME)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-DENORMAL-ATTRIBUTE FUNC MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-ENSURE-GRAD-DISPATCH-DECLS SEMANTIC-FUNCTION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-SPIRV-DENORM-EXECUTION-MODE FUNC MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-SPIRV-SUBGROUP-SIZE-EXECUTION-MODE FUNC MODULE SEMANTIC-FUNCTION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-ENSURE-GRAD-DISPATCH-DECLS SEMANTIC-FUNCTION)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HP-LOCAL-SIZE-DIMS LOCAL-SIZE-DECL)  hardware-profile.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-CHECK-KERNEL-WARP-COLLECTIVE-PINNING SEMANTIC-FUNCTION PINNED-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-REACHES-WARP-COLLECTIVE-P KNAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-FN-USES-WARP-COLLECTIVE-P NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-USES-WARP-COLLECTIVE-P X)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-CLUSTER-DIMS-ATTRIBUTE FUNC SEMANTIC-FUNCTION MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SUPPORTS-CLUSTERS-P ARCH)  types/registry.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-VENDOR ARCH)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SM-NUMBER ARCH)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RECORD-EFFECTIVE-CLUSTER-DIMS KERNEL-NAME DIMS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WARN-CLUSTER-DEGRADED KERNEL-NAME DECLARED)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-OCCUPANCY-BOUND FUNC KNAME MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%REPORT-REGISTER-BUDGET KNAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%KERNEL-REGISTERS-PER-THREAD KERNEL-NAME)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPV-KERNEL-REGISTER-DEMAND KERNEL-NAME)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DECLARED-LOCAL-SIZE-DIMS DECLARATIONS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EFFECTIVE-OCCUPANCY-TARGET KNAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%210-MARK-GRID-CONSTANT-TENSOR-MAPS FUNC SEMANTIC-FUNCTION MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%210-TENSOR-MAP-SPEC-P TYPE-SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-FUNCTION-BODY SEMANTIC-FUNCTION FUNC DI-SUBPROGRAM BUILDER MODULE DI-BUILDER LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-FUNCTION-BODY-BASE SEMANTIC-FUNCTION FUNC DI-SUBPROGRAM BUILDER MODULE DI-BUILDER LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INITIALIZE-FUNCTION-PARAMETERS BUILDER FUNC PARAM-NODES MODULE VAR-ENV &OPTIONAL IS-ENTRY-POINT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-ENTRY-RESTORE-SHARED-PTRS-FOR-IMPLODE BUILDER COMPONENTS TYPE-SPEC MODULE IS-ENTRY-POINT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-ENTRY-ILLEGAL-ADDRSPACE-P AS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-DYNAMIC-SMEM-BASE BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%226-ASSUME-OFFSET-ALIGNED BUILDER MODULE OFFSET ALIGN)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IMPLODE-VALUE BUILDER COMPONENTS TYPE-SPEC MODULE)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RECORD-BASE-FROM-LIST-FORM TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IMPLODE-VALUE BUILDER COMPONENTS TYPE-SPEC MODULE)  codegen/abi.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-EMIT-TMEM-PROLOGUE BUILDER MODULE KERNEL-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-KERNEL-TC-INFO KERNEL-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-POW2-COLUMNS COLUMNS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                 SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                   SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-KEYWORD-LITERAL-IR VALUE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-KEYWORD-CONSTANT KW)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-CELL-LITERAL-IR BUILDER MODULE VAR-ENV TYPE-SPEC VALUE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-TENSOR-SCRATCH-LITERAL-IR BUILDER MODULE VAR-ENV TYPE-SPEC VALUE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-ENUM-LITERAL-IR BUILDER VALUE LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-KEYWORD-CONSTANT KW)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-SCALAR-LITERAL-IR BUILDER VALUE LLVM-TYPE CRISP-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-DI-LOCATION NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TEMPLATE-ARITY NAME)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BUILD-CAST-IF-NEEDED BUILDER MODULE FROM-VAL FROM-TYPE-NAME TO-TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-CAT-SAFE TYPE-NAME TYPE-OBJ)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BF16-DEST-AS-I16-P TO-TYPE-NAME TO-LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%F32-TO-BF16-BITS-RNE BUILDER F32-VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BF16-AS-I16-P VAL FROM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARITH-CATEGORY TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-PRECISION-FMF INST)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ATTACH-DEBUG-LOC INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-DI-LOCATION NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-LOWER (OP
                                                                            (EQL
                                                                             '%216-LDMATRIX-B)) BUILDER MODULE ARG-VALS ARG-TYPES RESULT-TYPE)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC BUILDER MODULE BASE TYPE-NAME &REST ARGS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                           hw_tmp))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-SUFFIX TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC-SUFFIX CAT BITS LANES BASE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-WIDEN BUILDER MODULE VALUE FROM-TYPE TO-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-FLOAT-CONST BUILDER MODULE TYPE-NAME VALUE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-SPLAT BUILDER ELEM-CONST LANES LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                         hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-SUFFIX TYPE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-LLVM-TYPE BITS LANES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-LLVM-INT-TYPE BITS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-INTRINSIC BUILDER MODULE BASE CAT BITS LANES &REST ARGS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                           hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC-SUFFIX CAT BITS LANES BASE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-LLVM-TYPE BITS LANES)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-CONST BUILDER BITS LANES VALUE SIGNED-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-SPLAT BUILDER ELEM-CONST LANES LLVM-TYPE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-LLVM-INT-TYPE BITS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-LLVM-TYPE BITS LANES)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-ABS-DIFF-VALUE BUILDER MODULE A B A-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-INTRINSIC BUILDER MODULE BASE CAT BITS LANES &REST ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-LOWER-MIN-MAX-3 BUILDER MODULE ARG-VALS TYPE-NAME FLOAT-BASE INT-BASE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC BUILDER MODULE BASE TYPE-NAME &REST ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INT-INTRINSIC BUILDER MODULE BASE CAT BITS LANES &REST ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-APPROX-FLAGS INST)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-APPROX-TRANSCENDENTAL BUILDER MODULE X X-TYPE BASE NATIVE LIBDEVICE LIBDEVICE-FAST)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-VIA-FLOAT BUILDER MODULE X X-TYPE FN)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-NAMED BASE-NAME LANES)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MATH-CALL-NAME INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE ARITY SIZE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LIBDEVICE-FN-NAME BASE F32-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%NATIVE-BUILTIN-MANGLED-NAME BASE-NAME ARITY)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-APPROX-FLAGS INST)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                           hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-LOWER-DIVMOD BUILDER MODULE MODE ARG-VALS ARG-TYPES RESULT-TYPE TWO-VALUES-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-INT-DIVMOD BUILDER MODULE MODE A B TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-DIVMOD-HELPER MODULE MODE TYPE-NAME TWO-VALUES-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-INT-DIVMOD BUILDER MODULE MODE A B TYPE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROPAGATE-CALLEE-CC-TO-CALL CALL-INST CALLEE-FN-VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-LOWER-FP-TO-INT BUILDER MODULE BASE ARG-VALS ARG-TYPES RESULT-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC BUILDER MODULE BASE TYPE-NAME &REST ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-SQRT-CALL BUILDER MODULE X TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                           hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MATH-CALL-NAME INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE ARITY SIZE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-LOWER (OP
                                                                              (EQL
                                                                               '%216-LDMATRIX-B)) BUILDER MODULE ARG-VALS ARG-TYPES RESULT-TYPE)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC-SUFFIX CAT BITS LANES BASE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-HELPER-CALL BUILDER MODULE NAME RET-TYPE ARG-VALS BODY-FN)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROPAGATE-CALLEE-CC-TO-CALL CALL-INST CALLEE-FN-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BUILD-CAST-IF-NEEDED BUILDER MODULE FROM-VAL FROM-TYPE-NAME TO-TYPE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-ASH-BODY BUILDER MODULE X C X-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-TRANSCENDENTAL-CALL BUILDER MODULE X TYPE-NAME BASE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MATH-CALL-NAME INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE ARITY SIZE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LIBDEVICE-FN-NAME BASE F32-P)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-OCL-BUILTIN-NAME BASE BITS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                           hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-FMOD-BODY BUILDER MODULE X Y TYPE-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-FLOAT-CONST BUILDER MODULE TYPE-NAME VALUE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%211-LOWER KIND BUILDER MODULE ARG-VALS ARG-TYPES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BUILD-CAST-IF-NEEDED BUILDER MODULE FROM-VAL FROM-TYPE-NAME TO-TYPE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-HELPER-CALL BUILDER MODULE NAME RET-TYPE ARG-VALS BODY-FN)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%211-SHIFT-ROTATE-BODY BUILDER MODULE KIND X C X-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                             hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-INTRINSIC-SUFFIX CAT BITS LANES BASE-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%212-VOTE-LOWER KIND BUILDER MODULE PRED)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%212-PRED-I1 BUILDER PRED)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%225-CONST-TABLE-NAME CONSTS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%225-FNV1A-64 STRING)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%216-LDMATRIX-LOWER BUILDER MODULE ARG-VALS RESULT-TYPE NREGS TRANS)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%216-SHARED-ELEM-PTR BUILDER TENSOR-VAL R C ELEM-LLVM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%216-TO-I64 BUILDER V)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTR-AS PTR-VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%217-SWIZZLE-GEP BUILDER BASE OFF-BYTES S)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-EMIT-DIE BUILDER MODULE LOCATION &OPTIONAL NODE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP INFO)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-DIE-RECORD-GLOBAL MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-BUILD-BAIL-RETURN BUILDER)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-EMIT-LOG-MESSAGE NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-LOG-CAPACITY-WORDS)  compiler.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-LOG-GLOBAL MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-LOG-CAPACITY-WORDS)  compiler.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-LOG-SLOT BUILDER VALUE KIND)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-LLVM-FUNCTION-TYPE MODULE RETURN-TYPE-NAMES PARAM-TYPES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-EXPANDED-TYPES TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%171-LLVM-SYMBOL-NAME NAME)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-FUNCTION-CALL BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE SIG CALLEE-NAME LLVM-FN-TYPE PARAM-NODES PARAM-COUNT RETURN-TYPE-NAMES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-CALL-PASSES-FLAG-P CALLEE-SYM CALLEE-NAME MODULE PARAM-COUNT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-MAY-DIE-P NAME)  compiler.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-APPEND-FLAG-PARAM FN-TYPE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (PREPARE-CALL-ARGUMENTS BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ARG-NODES PARAM-TYPES PARAM-COUNT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                       SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPLODE-VALUE BUILDER AGG-VAL TYPE-SPEC)  codegen/abi.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RECORD-BASE-FROM-LIST-FORM TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPLODE-VALUE BUILDER AGG-VAL TYPE-SPEC)  codegen/abi.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-CALL-FLAG-ARG CALLEE CALLER-FN)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ATTACH-DEBUG-LOC INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROPAGATE-CALLEE-CC-TO-CALL CALL-INST CALLEE-FN-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-BUILD-BAIL-RETURN BUILDER)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-LET-BINDING BINDING BUILDER MODULE LET-ENV DI-BUILDER DI-SCOPE LOCATION-MAP MEMOIZED-AGGREGATES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DVEC-TYPE-LOOKUP TYPE-SYM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-EXPRESSION-IR BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                       SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%READONLY-SYMS-AFTER-BINDING SYMS BINDING)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-NODE-READONLY-TENSOR-PARAM-P ARRAY-NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%KERNEL-ENTRY-REASSEMBLY-P NAME NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-EXPRESSION-IR BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (PREPARE-CALL-ARGUMENTS BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ARG-NODES PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROPAGATE-CALLEE-CC-TO-CALL CALL-INST CALLEE-FN-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%IF-RESULT-LLVM-TYPE TYPE-SPEC MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-LLVM-RETURN-TYPE MODULE RETURN-TYPE-NAMES)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TERMINATOR-P BLOCK)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MEMBER-ACCESS-STRUCT-NAME OBJ-TYPE)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-TO-LLVM TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DVEC-TYPE-LOOKUP TYPE-SYM)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-DIE-INTRINSIC BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-CHECK-ID-NODES LOCATION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-SITE-OF EXPR)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TRY-PARSE-TYPED-LITERAL EXPR LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-INCOMPLETE-TYPE-ACCESSOR OP EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%225-UNINSTANTIATED-TEMPLATE-CONSTRUCTOR-P OP)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TEMPLATE-NAME NAME)  templates.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-FUNCTION-CALL OP EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-MAY-DIE-P NAME)  compiler.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-CURRENT-FUNCTION CONTEXT)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MULTI-PASS-MODE-P)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SINGLE-PASS-MODE-P)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-BEST-SIGNATURE OP EXPLICIT-ARG-TYPES CONTEXT)  type-checker.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TYPES-LIST-COMPATIBLE-P ARG-TYPES PARAM-TYPES)  type-checker.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INSTANTIATE-GENERIC-FUNCTION GENERIC-DEF EXPLICIT-ARG-TYPES CONTEXT LOCATION)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-ARGUMENT-BINDINGS GENERIC-DEF EXPLICIT-ARG-TYPES)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BIND-KEYWORD-ARGS FULL-ENV EXPLICIT-ARGS KEY-IDX NAME)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TYPES-LIST-COMPATIBLE-P ARG-TYPES PARAM-TYPES)  type-checker.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INJECT-DEFAULTS REMAINDER-ENV DEFAULTS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BIND-DEFAULTS-TO-DEFAULT-SCRATCH FN-NAME INJECTED-BINDINGS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SCRATCH-ALLOCATION-FORM-P FORM)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DEFAULT-SCRATCH-IMPLICIT-NAME FN-NAME PARAM-NAME)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LAZY-VARIANT-NAME BASE-NAME ACTIVE-ENV)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-PARAM-TYPE-NAME TYPE)  mangling.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LAZY-VARIANT-ALREADY-GENERATED VARIANT-NAME PARAM-TYPES &OPTIONAL (LLVM-PARAM-TYPES
                                                                                                                                                   PARAM-TYPES))  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LAZY-VARIANT-LLVM-NAME VARIANT-NAME PARAM-TYPES)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%171-LLVM-SYMBOL-NAME NAME)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INTERNAL-COMPILE-FUNCTION NAME EXPLICIT-ENV RETURN-TYPE PARAMS BODY DECLARATIONS LOCATION CONTEXT)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SINGLE-PASS-MODE-P)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (DETECT-AND-REGISTER-IMPLICIT-TEMPLATE NAME EXPLICIT-ENV RETURN-TYPE PARAMS BODY DECLARATIONS)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INCOMPLETE-TYPE-P TYPE-SPEC)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TEMPLATE-ARITY NAME)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-FUNCTION-SIGNATURE FORM LOCATION)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INTERNAL-DEF-FUNCTION NAME PARAMS DECLARATIONS BODY LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MF-REFUSE-BLOCK-AT-BOUNDARY NAME DECLARATIONS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MICROFLOAT-BLOCK-P TYPE)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RECORD-REGISTER-BUDGETS NAME DECLARATIONS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-REGISTER-BUDGET-DECL NAME DECLARATIONS LABEL)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-FUNCTION-DECLARATIONS PARAMS DECLARATIONS)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOUNDARY-STRUCT-TYPE-P TYPE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALIDATE-GRID-FUNCTION-RETURN-TYPE RETURN-TYPES)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-MMA-LOWERING-DECL DECL KERNEL-NAME PROFILE)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HP-MMA-LOWERINGS PROFILE)  hardware-profile.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-CLUSTER-SIZE-DECL DECL KERNEL-NAME DECLARATIONS)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PARSE-OCCUPANCY-TARGET-DECL NAME DECLARATIONS)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DECLARED-LOCAL-SIZE-DIMS DECLARATIONS)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HP-CHECK-WORKGROUP-BOUNDS KERNEL-NAME LOCAL-SIZE-DECL PROFILE)  hardware-profile.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HP-LOCAL-SIZE-DIMS LOCAL-SIZE-DECL)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INTERNAL-COMPILE-FUNCTION NAME EXPLICIT-ENV RETURN-TYPE PARAMS BODY DECLARATIONS LOCATION CONTEXT)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-TEMPLATE NAME PARAMS CONSTRAINTS BODY SIGNATURE)  templates.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SCAN-FOR-CARRIERS NAME BODY)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INJECT-IMPLICIT-ARGUMENTS NAME EXPLICIT-ENV)  environment.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALIDATE-RETURN-TYPES NAME BODY ENV CONTEXT DECLARED-RETURN-TYPES LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-BODY-EXPRESSIONS BODY-LIST ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-RECORD-SUMMARY NAME SUMMARY)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-SUMMARY-KEY NAME)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-LAZY-VARIANT-IR AST-NODE VARIANT-NAME &OPTIONAL BASE-NAME)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-LLVM-IR SEMANTIC-FUNCTION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%219-BOOL-PARAM-HINT OP ARG-TYPES)  type-checker.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TYPES-COMPATIBLE-P ARG-TYPE PARAM-TYPE)  type-checker.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXCLUDED-TEMPLATE-BASE-TYPE-P BASE-TYPE)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TYPE-SPEC-EQUAL-P T1 T2)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TYPE-SPEC-EQUAL-P T1 T2)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TYPE-ATOM-EQUAL-P A B)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CT-QUALIFIED-ARG-FITS-BARE-PARAM-P ARG-TYPE PARAM-TYPE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%STRUCT-HAS-REQUIRED-CT-MEMBER-P STRUCT-NAME)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (HAS-ANCESTOR-PATH? FROM-TYPE TO-TYPE VISITED)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (HAS-ANCESTOR-PATH? FROM-TYPE TO-TYPE VISITED)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-STRUCT-MUTATING-CALL OP EXPLICIT-ARG-NODES ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BOUNDARY-STRUCT-TYPE-P TYPE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNIFORMITY-OF-ALL NODES ENV)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNIFORMITY-JOIN STATES)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-WARP-INDEX-DIVISION-P NODE)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-LANE-INDEX-NODE-P N)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-LANE-INDEX-NODE-P N)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-ONE-DIMENSIONAL-WORKGROUP-P)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DECLARED-LOCAL-SIZE-DIMS DECLARATIONS)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-SUMMARY-KEY NAME)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-SUMMARY-RESULT SUMMARY)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UNIFORMITY-JOIN STATES)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BRAND-ACTIVE-P BRAND-DEF)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%FIND-BRAND-OWNER-VAR BRAND-NAME SIG-PARAMS ARG-NODES)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-BRAND-FOR-OWNER BRAND-NAME OWNER-TYPE)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-BRAND-TYPE BRAND-NAME VAR-REF &OPTIONAL BASE-TYPE)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-DERIVED-TYPE NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALIDATE-DERIVED-TYPE-REGISTRATION NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%UPDATE-DERIVED-TYPE-RELATIONSHIPS NEW-NODE NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-DERIVED-IN-CRISP-TYPES NEW-TYPE-NAME BASE-TYPE)  types/hierarchy.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-SUMMARY-KEY NAME)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-NOTE KIND NAME LOCATION &OPTIONAL NESTED)  analysis/control.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-BARRIER-REFUSAL NAME-STR SCOPE-WORD LOCATION)  analysis/control.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-COLLECTIVE-REFUSAL NAME LOCATION)  analysis/control.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%222-SOA-MEMBER-ACCESS OP MEMBER-NAME EXPR OBJ-TYPE ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-STRUCT-LAYOUT STRUCT)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-MEMBER-SIZE-ALIGN TYPE)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-TYPE-ENTRY TYPE)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-NATIVE-SIZE TYPE-SPEC)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-NATIVE-SIZE TYPE-SPEC)  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-NATIVE-BASE-ALIGNMENT TYPE-SPEC)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-NATIVE-BASE-ALIGNMENT TYPE-SPEC)  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%STRUCT-NATIVE-ALIGNMENT STRUCT-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-NATIVE-BASE-ALIGNMENT TYPE-SPEC)  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-MEMBER-VIEW-FORM SV-FORM STRUCT-NAME ADDR ALIGN MEMBER-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-MEMBER-SIZE-ALIGN TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-LAYOUT-FORM STRUCT-NAME PITCH-FORM &OPTIONAL MEMBER)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-ULONG-LITERAL N)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-LAYOUT-PLAN STRUCT-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-MEMBER-SIZE-ALIGN TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ENSURE-STORAGE-STRUCT-INSTANTIATED BASE PARAMS)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (INSTANTIATE-TEMPLATE NAME-OR-TMPL CONCRETE-TYPES &OPTIONAL OVERRIDE-NAME)  templates.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-MEMBER-ROW STRUCT MEMBER-NAME)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-STRUCT-LAYOUT STRUCT)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-MEMBER-VIEW-FORM V-FORM STRUCT ADDR MEMBER-NAME &OPTIONAL ALIGN)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-STRUCT-LAYOUT STRUCT)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-MEMBER-ROW STRUCT MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-ULONG-LITERAL N)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-ALIGN TYPE)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ANALYZE-FUNCTION-CALL OP EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-EMIT-DIE BUILDER MODULE LOCATION &OPTIONAL NODE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP INFO)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AREF-CELL-SPEC ARRAY-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AREF-FIXED-ARRAY-IR ARRAY-NODE ARRAY-TYPE INDEX-VAL BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TRY-INLINE-STRUCT-ARRAY-FIELD-PTR ARRAY-NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LOOKUP-FIELD-PHYSICAL-INDEX STRUCT-DEF FIELD-NAME-STR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                       SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AREF-TENSOR-IR ARRAY-NODE CELL-SPEC ELEMENT-TYPE INDEX-VAL BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARRAY-NODE-READONLY-TENSOR-PARAM-P ARRAY-NODE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTR-AS PTR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%217-SWIZZLE-GEP BUILDER BASE OFF-BYTES S)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ATTACH-INVARIANT-LOAD LOADED-INST MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AREF-CELL-IR ARRAY-NODE CELL-SPEC ELEMENT-TYPE INDEX-VAL BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%DVEC-COERCE-ELEMENT-IR ELEM-NODE COMP-TYPE COMP-LLVM-TYPE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COERCE-TO-I64 BUILDER VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-BUMP-PTR BUILDER BASE-PTR OFFSET-BYTES ADDR-SPACE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-SOURCE-ADDR CANON)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-SOURCE-HEAD CANON)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-BUILD-STORAGE BUILDER MODULE ADDR-SPACE SRC-PARENT NEW-PTR NEW-BYTESIZE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-EMIT-BOUNDS-CHECK BUILDER MODULE RANK EXPLICIT-LEN OFFSET-ELEMS OFFSET-BYTES ELEM-SIZE SRC-BYTESIZE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-DIE-INTRINSIC BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-CELL-VALUE BUILDER MODULE ADDR-SPACE SRC-PARENT SRC-PTR SRC-BYTESIZE OFFSET-ELEMS ELEM-SIZE RESULT-UNDEF)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-BUILD-STORAGE BUILDER MODULE ADDR-SPACE SRC-PARENT NEW-PTR NEW-BYTESIZE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-TENSOR-VALUE BUILDER RANK STRIDES EXTENTS EXPLICIT-LEN NEW-BYTESIZE ELEM-SIZE RESULT-UNDEF NEW-STORAGE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-BUILD-ZERO-I64-ARRAY RANK)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-ROW-MAJOR-STRIDES EXTENTS)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MV-BUILD-CONST-I64-ARRAY BUILDER RANK VALUES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%195-BUILD-ATOMIC-LOAD BUILDER MODULE PTR LLVM-TYPE ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%195-MAKE-RELAXED-DEVICE INST MODULE ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%184-DEVICE-SYNC-SCOPE MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%195-ATOMIC-ALIGNMENT ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%195-BUILD-ATOMIC-STORE BUILDER MODULE PTR VAL ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%195-MAKE-RELAXED-DEVICE INST MODULE ELEM-TYPE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%184-DEVICE-SYNC-SCOPE MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SV-TO-I64 BUILDER VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-BUILTIN-VEC3 BUILDER MODULE SPIRV-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-SREG-VEC3 BUILDER MODULE SREG-BASE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-SREG-SCALAR BUILDER MODULE SREG-BASE DIM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-SYNTHESIZE-GLOBAL-ID-VEC3 BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-SREG-SCALAR BUILDER MODULE SREG-BASE DIM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-SYNTHESIZE-GLOBAL-SIZE-VEC3 BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-SREG-SCALAR BUILDER MODULE SREG-BASE DIM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-ZERO-VEC3 BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CALL-SPIRV-VEC3-BUILTIN BUILDER MODULE SPIRV-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-VEC3-I64 BUILDER VEC-VAL DIM NAME-SUFFIX)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CALL-SPIRV-VEC3-BUILTIN BUILDER MODULE SPIRV-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CALL-SPIRV-UINT-BUILTIN BUILDER MODULE SPIRV-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-LOCAL-LINEAR-ID BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-BUILTIN-VEC3 BUILDER MODULE SPIRV-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-FLAT-LINEAR-ID-FROM-VECS BUILDER LID-VEC LWS-VEC NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-VEC3-I64 BUILDER VEC-VAL DIM NAME-SUFFIX)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-PRODUCT-OF-VEC3 BUILDER MODULE SPIRV-NAME RESULT-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-BUILTIN-VEC3 BUILDER MODULE SPIRV-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-VEC3-I64 BUILDER VEC-VAL DIM NAME-SUFFIX)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-GLOBAL-LINEAR-ID BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-BUILTIN-VEC3 BUILDER MODULE SPIRV-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-FLAT-LINEAR-ID-FROM-VECS BUILDER LID-VEC LWS-VEC NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-VEC3-I64 BUILDER VEC-VAL DIM NAME-SUFFIX)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-SYNTHESIZE-WARP-ID BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-LOCAL-LINEAR-ID BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CALL-SPIRV-UINT-GLOBAL-BUILTIN BUILDER MODULE SPIRV-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-WARP-SREG BUILDER MODULE SREG-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-SYNTHESIZE-WARP-COUNT BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SUPPORTS-CLUSTERS-P ARCH)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CLUSTER-BARRIER BUILDER)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-BARRIER BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-CONTROL-BARRIER BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MARK-FUNCTION-CONVERGENT FN MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-SPLIT-BARRIER BUILDER MODULE PHASE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-SYNCWARP BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-WARP-BARRIER BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MARK-FUNCTION-CONVERGENT FN MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-MEMBAR-GL BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-MEMORY-BARRIER BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-MEMBAR-CTA BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-MEMORY-BARRIER-WORKGROUP BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-WORKGROUP-SLOT MODULE LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%194-WORKGROUP-BARRIER BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-BARRIER BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-CONTROL-BARRIER BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-EMIT-I32 BUILDER MODULE OP VAL IDX WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-PTX BUILDER MODULE OP VAL IDX WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-SPV BUILDER MODULE OP VAL IDX WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-CHECK-PINNED LOCATION)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CALL-SPIRV-UINT-GLOBAL-BUILTIN BUILDER MODULE SPIRV-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-SPV-TARGET BUILDER LANE OP IDX WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-EMIT-I64 BUILDER MODULE OP VAL64 IDX WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-EMIT-I32 BUILDER MODULE OP VAL IDX WIDTH)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ATTACH-LOOP-UNROLL-METADATA LATCH-BR MODULE SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EFFECTIVE-LOOP-UNROLL SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LOOP-VARIANT-COERCE BUILDER VALUE LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-CALL BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL
                                                                                                                       hw_tmp))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%184-CALL-WITH-LOOP-EXIT-TARGET BUILDER THUNK)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%197-AREF-ELEMENT-POINTER AREF-NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP WHAT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TMA-LOOKUP-DESCRIPTOR-PTR BUILDER VAR-ENV SRC-NAME GLOB-PTR-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-LINEAR-TID BUILDER MODULE ONE-D-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-X BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-Y BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-Z BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-NTID-X BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-NTID-Y BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-STAGE-BASE-I32 BUILDER VAR-ENV NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%199-ASM BUILDER ARG-TYPES ARGS ASM CONSTRAINTS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-EVENT-TYPE MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-TMA-MBAR-GLOBAL MODULE &OPTIONAL (COUNT
                                                                                                             1))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-X BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-Y BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-TID-Z BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-INIT-SHARED BUILDER MODULE MBARRIER-PTR COUNT-VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBAR-SLOT-PTR BUILDER MBAR-BASE I)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-FENCE-PROXY-ASYNC-SHARED BUILDER)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MODULE-HAS-CLUSTER-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-NTID-X BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-NTID-Y BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-READ-NTID-Z BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-ASYNC-WORK-GROUP-COPY BUILDER MODULE DST-AS3 SRC-AS1 NUM-I64 EVENT-IN ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-EVENT-TYPE MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-MANGLE-ELEM ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-SPIRV-WAIT-GROUP-EVENTS BUILDER MODULE EVENTS-AS4-PTR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CP-ASYNC-ELEM BUILDER MODULE DST-PTR SRC-PTR ELEM-BYTES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CP-ASYNC-COMMIT-GROUP BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VECTOR-ELEM-TYPE TILE-TYPE-SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CP-ASYNC-MBARRIER-ARRIVE-NOINC-SHARED BUILDER MODULE MBARRIER-PTR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CP-ASYNC-WAIT-GROUP BUILDER MODULE N)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%217-RING-COUNTER BUILDER RING)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%217-EMIT-COUNTED-WAIT BUILDER MODULE RING ARRIVALS DEPTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%217-RING-COUNTER BUILDER RING)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CP-ASYNC-WAIT-GROUP BUILDER MODULE N)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COERCE-TO-I32 BUILDER VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-ARRIVE-EXPECT-TX BUILDER MBAR-ADDR-I32 TX-BYTES-I32)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-MULTICAST-LEADER-PRED BUILDER MODULE PLAN &OPTIONAL ROT-SRC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-WARP-SREG BUILDER MODULE SREG-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CLUSTER-AXIS-SREG AXIS)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-TMA-BULK-TENSOR-G2S-2D BUILDER MODULE DST-SMEM-PTR MBAR-PTR TENSORMAP-PTR COORD0 COORD1 &OPTIONAL (MCAST-MASK
                                                                                                                                                                              0) (MCAST-P
                                                                                                                                                                                  NIL))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-TMA-BULK-TENSOR-G2S-2D-BASE BUILDER MODULE DST-SMEM-PTR MBAR-PTR TENSORMAP-PTR COORD0 COORD1 &OPTIONAL (MCAST-MASK
                                                                                                                                                                                     0) (MCAST-P
                                                                                                                                                                                         NIL))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-MULTICAST-MASK-VALUE BUILDER MODULE PLAN)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CLUSTER-AXIS-STRIDES DIMS)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-WARP-SREG BUILDER MODULE SREG-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CLUSTER-AXIS-SREG AXIS)  analysis/control.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%156-AWAIT-SLOT BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP BARRIER-I BASE-NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-TRY-WAIT-PARITY BUILDER MBAR-ADDR-I32 PHASE-I32)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-MODULE-CAN-DIE-P)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-LOAD-DIE-SITE-RELAXED BUILDER MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-DIE-RECORD-GLOBAL MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-BUILD-BAIL-RETURN BUILDER)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-FENCE-ACQ-REL BUILDER SCOPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MAPA-SHARED-CLUSTER BUILDER ADDR-I32 RANK-I32)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-ARRIVE-CLUSTER BUILDER PEER-ADDR-I32)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-ARRIVE-SHARED BUILDER MODULE MBARRIER-PTR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPIRV-GET-OR-CREATE-FN MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-OP-ELEM-LLVM NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-NODE-ELEM NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-FILL BUILDER MODULE INIT-VAL ELEM-LLVM ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-FILL-IMPL (LOWERING
                                                                                    (EQL
                                                                                     XE-NATIVE)) BUILDER MODULE INIT-VAL ELEM-LLVM ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE ELEM-LLVM ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE-IMPL (LOWERING
                                                                                        (EQL
                                                                                         XE-NATIVE)) ELEM-LLVM ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-NATIVE-SUBGROUP-WIDTH)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-NOTE-OPERAND-ELEM KIND)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-NATIVE-ELEM-KIND ELEM-LLVM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-COERCE-SCALAR BUILDER VAL WANT-TY NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LLVM-FLOAT-WIDTH TY)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE-IMPL (LOWERING
                                                                                      (EQL
                                                                                       XE-NATIVE)) ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-LOAD BUILDER MODULE TENSOR-VAL OROW OCOL ELEM-LLVM ROWS COLS USE LAYOUT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-LOAD-IMPL (LOWERING
                                                                                    (EQL
                                                                                     XE-NATIVE)) BUILDER MODULE TENSOR-VAL OROW OCOL ELEM-LLVM ROWS COLS USE LAYOUT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TENSOR-PTR+STRIDE BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TENSOR-PTR+STRIDE-IMPL (LOWERING
                                                                                                     (EQL
                                                                                                      XE-NATIVE)) BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-SPLIT-ORIGIN BUILDER ORIGIN)  compiler.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TENSOR-PTR+STRIDE-IMPL (LOWERING
                                                                                                       (EQL
                                                                                                        XE-NATIVE)) BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ATTACH-CACHE-CONTROL-LOAD PTR MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CACHE-CONTROL-SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTR-AS PTR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-PTR-TYPE &OPTIONAL (AS
                                                                                               1))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-LLVM-BYTES ELEM-LLVM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%LLVM-FLOAT-WIDTH TY)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE-IMPL (LOWERING
                                                                                      (EQL
                                                                                       XE-NATIVE)) ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-SURFACE BUILDER TENSOR-VAL ELEM-BYTES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-COORD BUILDER OROW OCOL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-STORE BUILDER MODULE TENSOR-VAL MATRIX-VAL OROW OCOL ELEM-LLVM ROWS COLS USE LAYOUT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-STORE-IMPL (LOWERING
                                                                                     (EQL
                                                                                      XE-NATIVE)) BUILDER MODULE TENSOR-VAL MATRIX-VAL OROW OCOL ELEM-LLVM ROWS COLS USE LAYOUT)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TENSOR-PTR+STRIDE BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTR-AS PTR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-PTR-TYPE &OPTIONAL (AS
                                                                                               1))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-LLVM-BYTES ELEM-LLVM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-SURFACE BUILDER TENSOR-VAL ELEM-BYTES)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%XE-COORD BUILDER OROW OCOL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TENSOR-PTR+STRIDE BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BLOCK-PREFETCH BUILDER MODULE PTR STRIDE-VAL ROWS COLS &OPTIONAL (ELEM-BYTES
                                                                                                                                    4))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTR-AS PTR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-PTR-TYPE &OPTIONAL (AS
                                                                                             1))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-LLVM-BYTES ELEM-LLVM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-MAP-IR NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-VAR-STORAGE NODE NAME VAR-ENV)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-EMIT-MAP-LOOP NODE BUILDER MODULE ROWS COLS USE PRIMARY-PTR PER-ELEM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-NODE-ELEM NODE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-LENGTH BUILDER MODULE MAT-VAL ELEM-LLVM ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-TYPE ELEM-LLVM ROWS COLS USE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (TERMINATOR-P BLOCK)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-ACCESS-CHAIN BUILDER MODULE MAT-PTR IDX-I64)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-PTR-TYPE &OPTIONAL (AS
                                                                                               1))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-MAP2-IR NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ROWS COLS USE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-VAR-STORAGE NODE NAME VAR-ENV)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-EMIT-MAP-LOOP NODE BUILDER MODULE ROWS COLS USE PRIMARY-PTR PER-ELEM)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-ACCESS-CHAIN BUILDER MODULE MAT-PTR IDX-I64)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-INDEX-I32 BUILDER IDX-VAL IDX-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-CAS-INT-WIDTH-FOR ELEM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-MMA NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-MMA-BS NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                       SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BARRIER-ADDR BUILDER BAR-VAL)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-KERNEL-TC-INFO KERNEL-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYNC-MBAR-GLOBAL MODULE KERNEL N)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SHARED-GLOBAL MODULE NAME LLVM-TYPE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBAR-SLOT-PTR BUILDER MBAR-BASE I)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                           tc))  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SHARED-GLOBAL MODULE NAME LLVM-TYPE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                     ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-CP-DESC BUILDER BASE-PTR BYTE-OFF)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SMEM-DESC BUILDER BASE-PTR KSLICE-BYTE-OFF)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IDESC-BS M N INFO A-SF-ID B-SF-ID)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-COMMIT-ASM BUILDER MBAR-ADDR-I32)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                       ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-EMIT-SYNC-WAIT BUILDER SITE MBAR-ADDR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ENTRY-COUNTER BUILDER NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-TRY-WAIT-PARITY BUILDER MBAR-ADDR-I32 PHASE-I32)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                       ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-MMA-PLAIN NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                       SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BARRIER-ADDR BUILDER BAR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-KERNEL-TC-INFO KERNEL-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYNC-MBAR-GLOBAL MODULE KERNEL N)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBAR-SLOT-PTR BUILDER MBAR-BASE I)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IDESC M N ELEM B-ELEM)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-MMA-KIND ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INT-OPERAND-P ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-SIGNED-P ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INT-OPERAND-P ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-MMA-KIND ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                           tc))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                     ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SMEM-DESC BUILDER BASE-PTR KSLICE-BYTE-OFF)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%213-SMEM-DESC-MN BUILDER BASE-PTR KSLICE-BYTE-OFF LBO-BYTES)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-COMMIT-ASM BUILDER MBAR-ADDR-I32)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ENTRY-COUNTER BUILDER NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-TRY-WAIT-PARITY BUILDER MBAR-ADDR-I32 PHASE-I32)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-LD NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-STRUCT-OF-REGS MODULE REG-TY NACC)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-TMA-STORE NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%TMA-LOOKUP-DESCRIPTOR-PTR BUILDER VAR-ENV SRC-NAME GLOB-PTR-TYPE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-STAGE-BASE-I32 BUILDER VAR-ENV STAGE SPEC)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                   ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-LD32 BUILDER MODULE TADDR)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-STRUCT-OF-REGS MODULE REG-TY NACC)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-GEN-LOAD-SCALES NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-NODE-IR (NODE
                                                                                     SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BARRIER-ADDR BUILDER BAR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-READ-WARP-SREG BUILDER MODULE SREG-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                         tc))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                   ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-BARRIER-ADDR BUILDER BAR-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                       tc))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-COMMIT-ASM BUILDER MBAR-ADDR-I32)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                                 ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%NVVM-INT8-SIGNS-OF NODE)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-NVVM-WGMMA BUILDER MODULE D-VAL A-PTR B-PTR ACC-TYPE N &OPTIONAL SWIZZLE-P (K
                                                                                                                                                   8) ELEM (B-MAJOR
                                                                                                                                                            K))  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-FENCE-PROXY-ASYNC-SHARED BUILDER)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-BARRIER BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-WGMMA-MMA-ONLY BUILDER MODULE D-VAL A-PTR B-PTR ACC-TYPE N SWIZZLE-P KSLICE-OFF &OPTIONAL ELEM B-MN-LBO)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-INTEGER-P ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-ACC-ELEM ACC-TYPE)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-MAKE-DESC BUILDER BASE-PTR &OPTIONAL SWIZZLE-P (KSLICE-BYTE-OFF
                                                                                                                            0))  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%198-WGMMA-MAKE-DESC-MN BUILDER BASE-PTR KSLICE-BYTE-OFF LBO-BYTES)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-ASM-STRING NACC N &OPTIONAL ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-OPERAND-MNEMONIC ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-SIGNED-P ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INT-OPERAND-P ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-CONSTRAINTS NACC &OPTIONAL INT-P)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%WGMMA-STRUCT-OF-REGS MODULE REG-TY NACC)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-INLINE-ASM-CALL BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-SHAPE-FOR-ELEM SHAPES ELEM)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-SHAPE-ENTRY-TYPE ENTRY)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-SHAPE-ENTRY-DIMS ENTRY)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MMA-SHAPE-ENTRY-DIMS ENTRY)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-SIGN-MASK A-NODE B-NODE C-NODE)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ELEM-SIGNED-P ELEM)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-MMA BUILDER MODULE A-VAL B-VAL C-VAL ELEM-LLVM M N K)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-MMA-IMPL (LOWERING
                                                                                   (EQL
                                                                                    XE-NATIVE)) BUILDER MODULE A-VAL B-VAL C-VAL ELEM-LLVM M N K)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COOP-CALL BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-NVVM-MMA BUILDER MODULE A-VAL B-VAL C-VAL)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%NVVM-FRAG-FORMAT LLVM-ELEM-TYPE)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-NVVM-MMA-INT8 BUILDER MODULE A-VAL B-VAL C-VAL)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-NVVM-MMA-F64 BUILDER MODULE A-VAL B-VAL C-VAL)  mma.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BFLOAT-TYPE) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                   tc))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                             ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-SYNC-MBAR-GLOBAL MODULE KERNEL N)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBARRIER-INIT-SHARED BUILDER MODULE MBARRIER-PTR COUNT-VAL)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-MBAR-SLOT-PTR BUILDER MBAR-BASE I)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-FENCE-PROXY-ASYNC-SHARED BUILDER)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-BARRIER BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%193-MAY-DIE-P NAME)  compiler.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-BUILD-ALLOCA BUILDER TYPE NAME) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COLLECT-READONLY-TENSOR-PARAM-SYMS SEMANTIC-FUNCTION)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (GENERATE-EXPRESSION-IR BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-EMIT-TMEM-EPILOGUE BUILDER MODULE KERNEL-NAME)  codegen.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-KERNEL-TC-INFO KERNEL-NAME)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-POW2-COLUMNS COLUMNS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-ASM BUILDER ASM &OPTIONAL (CONSTRAINTS
                                                                                             ~{memory}) RET-TYPE PTYPES ARGS)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PTX-BARRIER BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-LINEAR-TID BUILDER MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-IF BUILDER TEST THUNK &OPTIONAL (LABEL
                                                                                                   tc))  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%208-TMEM-SLOT MODULE)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%MODULE-HAS-CLUSTER-P)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ARCH-SUPPORTS-CLUSTERS-P ARCH)  types/registry.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GEN-NVVM-CLUSTER-BARRIER BUILDER)  codegen.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - (%FN-NAME-IS-GRAD-P NAME)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-BACKWARD-FUNCTION-AST NAME PARAMS DECLARATIONS BODY-FORMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%TRIVIAL-ACCESSOR-BODY-P BODY-FORMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-FUNCTION-DECLARATIONS PARAMS DECLARATIONS)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%COLLECT-RECORD-PARAM-INFO ENV PKG)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TO-BASE-TYPE-FOR-STRUCTS-OR-RECORDS PD-TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-HANDLE-PARAM-TYPE-P PD-TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-TENSOR-PARAM-TYPE-P PD-TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%IS-TENSOR-ALIAS SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-CELL-PARAM-TYPE-P PD-TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-RECORD-RUNTIME-FIELDS REC-TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%ACTIVE-SCALAR-PARAM-SET PARAMS BODY-FORMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%ACTIVE-SCALAR-VARS EXPR ENV)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-OP-FORM-OP EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ASV-UNION EXPRS ENV)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ACTIVE-SCALAR-VARS EXPR ENV)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-OP EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ACTIVE-SCALAR-VARS EXPR ENV)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%COLLECT-ALL-DIFF-PARAM-SYMS-FOR-RETURN ENV RECORD-PARAM-INFO &OPTIONAL ACTIVE-SET)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%COUNT-ACTIVE-CONTRIBUTIONS PD-TYPE SYM ACTIVE-SET &OPTIONAL RECORD-INFO)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%COUNT-DIFFERENTIABLE-CONTRIBUTIONS PD-TYPE &OPTIONAL RECORD-INFO)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%RESOLVE-TO-BASE-TYPE-FOR-STRUCTS-OR-RECORDS PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-HANDLE-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-RECORD-RUNTIME-FIELDS REC-TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%BUILD-RECORD-PARAM-FIELD-ADJS-HT RECORD-PARAM-INFO)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%COUNT-ACTIVE-CONTRIBUTIONS PD-TYPE SYM ACTIVE-SET &OPTIONAL RECORD-INFO)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FUNCTION-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%HAS-TENSOR-DIFF-PARAM-P ENV)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-HANDLE-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-HOF-DIFFERENTIABLE-FUNCTION NAME ENV FLOAT-PARAM-SYMS FN-PARAM-ENTRIES N-RETURN BODY-FORMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-BACKWARD-COMPANION-AST-BODY NAME PARAMS ENV DECLARATIONS BODY-FORMS PKG N-FLOAT-PARAMS N-RETURN RETURN-TYPES-NON-VOID RECORD-PARAM-INFO RECORD-PARAM-FIELD-ADJS-HT ALL-DIFF-PARAM-SYMS-FOR-RETURN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROMOTE-TO-FLOAT-ADJOINT TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-VECTOR-ADJOINT-TYPE TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-ADJOINT-TYPE TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-ENSURE-SHADOW-STRUCT STRUCT-SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHADOW-TYPE-NAME-FOR STRUCT-TYPE-NAME)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (DEF-STRUCT NAME &REST MEMBERS)  macros.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BRAND &REST ARGS)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-BRAND-DEFINITION STRUCT-NAME BRAND-FORM)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (PARSE-BRAND-DECLARATION BRAND-FORM)  types/brand.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BRAND-ACTIVE-P BRAND-DEF)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-DERIVED-TYPE NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY
                                                                                                                  STRUCT))  structs.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALIDATE-AND-REORDER-STRUCT-ARGS STRUCT-NAME DEFINED-MEMBERS ARGS)  structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-SHADOW-DEF-STRUCT-FORM DEF-STRUCT-FORM &OPTIONAL STRUCT-NAME-SET)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ADJ-TYPE-FOR-FIELD FORWARD-TYPE &OPTIONAL STRUCT-NAME-SET)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-NARROW-FLOAT-SCALAR-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (BRAND &REST ARGS)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (DEF-STRUCT NAME &REST MEMBERS)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-TENSOR-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%GET-TENSOR-CT CANON)  analysis/structs.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-CELL-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-CELL-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-CELL-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-ENUM-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-SCALAR-ADJOINT-TYPE TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-PROMOTES-TO-DOUBLE-P TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%PROMOTE-TO-FLOAT-ADJOINT TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%COLLECT-TENSOR-PARAM-INFO ENV PKG)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-HANDLE-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-VECTOR-ADJOINT-TYPE TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%INTEGER-TENSOR-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-TENSOR-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%ENSURE-TENSOR-READ-WRITE TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CRISP-HANDLE-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (FLATTEN-ANF-BODY ANF-BODY)  anf-transform.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-RETURN-VARS FLAT-ANF)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%CHECK-FN-BODY-FOR-MUTATIONS BODY-FORMS PARAM-NAMES FN-NAME)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%GENERATE-BACKWARD-FUNCTION-WALK FLAT-ANF FLOAT-PARAM-SYMS T-GRAD-SYMS RETURN-VARS &OPTIONAL TENSOR-INPUTS-HT ANY-DOUBLE RETURN-ADJ-TYPES)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-SINGLE-VALUE-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                    T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-RESOLVE-VIEW-ALIAS SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-OP-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-OP-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HW-OP-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-RAW-INTEGER-LITERAL FORM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-WIDTH-FORM EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%175-BROADCAST-VJP-FORM G VALUE-ADJ IDX TAIL WIDTH-FORM ZERO)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-BACKWARD-BASE V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHUFFLE-FORM-WIDTH-FORM EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-REM-OR-MOD-FORM-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-HANDLE-REM-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-WIDENING-CONVERSION-FORM-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-HANDLE-WIDENING-CONVERSION-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-INERT-RING-GET-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-MATH-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-CRISP-SYM NAME)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%185-OP-NAMED-P SYM NAME)  analysis/ops.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%QINT-NARROWING-TARGET OP)  mma.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-MATH-AND-TRIG-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-TILDE-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-RESOLVE-VIEW-ALIAS SYM)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-VIEW-ADJOINT VIEW)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%AD-VIEW-ADJOINT VIEW)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-MEMBER-READ-PARTS EXPR TENSOR-INPUTS-HT)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-HANDLE-SOA-MEMBER-READ-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN TENSOR-INPUTS-HT)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-MEMBER-READ-PARTS EXPR TENSOR-INPUTS-HT)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%188-NARROW-TO-GRAD-ELEM VALUE ELEM-TYPE)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-GRAD-MEMBER-TYPE SV-TYPE ACC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-AOS-MEMBER-ROW STRUCT MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SHADOW-TYPE-NAME-FOR STRUCT-TYPE-NAME)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%223-SOA-VECTOR-ADJOINT-TYPE TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-SUB-FN-CALL-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN HOF-HANDLER-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-FOREIGN-BACKWARD FN ARGS T-ADJ-FORMS PKG EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-SUB-FN-BACKWARD FN ARGS BKWD-FN T-ADJ-FORMS N-FP PKG EMIT-FN LOCAL-ADJ-FN &OPTIONAL (SYM-PREFIX
                                                                                                                                                        BW))  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%189-COMPANION-BOUNDARY-KINDS BKWD-FN N-SEEDS N-DELTAS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%189-SCALAR-ADJ-KIND TYPE-SPEC)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%189-AGREED-KIND KINDS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%189-SEED-AT-COMPANION-KIND FORM KIND)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%224-SHADOW-LEAF-ADJS ENTRY)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%NESTED-FIELD-INFO-P FIELD-INFO)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%IS-ACCESSOR-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BACKWARD-SKIP-FN-P FN-SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BACKWARD-SKIP-FN-P-145P1 FN-SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BACKWARD-SKIP-FN-P-145P1-BASE FN-SYM)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-ACCESSOR-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%STRIP-ACCESSOR-TILDES ACCESSOR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%NESTED-FIELD-INFO-P FIELD-INFO)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-CONSTRUCTOR-BACKWARD V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALUE-IF-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-VALUE-IF-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                  T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BACKWARD-VALUE-EXPR V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                               T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALUE-IF-P EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-VALUE-IF-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                      T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALUE-LET-P EXPR)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-VALUE-LET-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                       T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%BACKWARD-VALUE-EXPR V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                   T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-SINGLE-VALUE-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                          T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%FORMS->PROGN FORMS)  autodiff.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%VALUE-LET-P EXPR)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - - (%HANDLE-VALUE-LET-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                                                                   T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - - (%EMIT-SUB-FN-BACKWARD FN ARGS BKWD-FN T-ADJ-FORMS N-FP PKG EMIT-FN LOCAL-ADJ-FN &OPTIONAL (SYM-PREFIX
                                                                                                                                                    BW))  autodiff.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - (COMPILE-DEF-FUNCTION FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - (%PRE-REGISTER-HOF-TEMPLATES)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (%EXTRACT-FN-BODY-AND-DECLARATIONS BODY-AND-LOC)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (%DETECT-HOF-PARAM-VIA-FUNCALL PARAMS FN-BODY)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%TREE-HAS-FUNCALL-P TREE TARGET-SYM)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - - (%TREE-HAS-FUNCALL-P TREE TARGET-SYM)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - - - - - (%REGISTER-HOF-ENTRY NAME TYPE-DESC PARAMS FN-PARAM-IDX FN-PARAM-SYM FLOAT-PARAM-SYMS CLEAN-BODY N-FLOAT-PARAMS N-RETURN)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - (MULTI-PASS-MODE-P)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - (%234-SCAN-REACHABLE-TEMPLATES)  analysis/core.lisp
- - - - - - - - - - - - - - - - - - - - - - - - - - (%234-CALLABLE-TEMPLATE-BODY-P BODY)  environment.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - - - - - - (SHALLOW-ANALYZE-BODY FORMS)  analysis/core.lisp [See above]
- - - - - - - - - - - - - - - - - - - (%220-EXPAND-TEMPLATE-ALIAS-APPLICATION SPEC)  environment.lisp
- - - - - - - - - - - - - - - - - - - - (%240-RESOLVE-CALLS SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - (%240-RESOLVE-CALLS SPEC)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - (BRAND-ACTIVE-P BRAND-DEF)  types/brand.lisp [See above]
- - - - - - - - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - (VALID-FUNCTION-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (GET-TEMPLATE-ARITY NAME)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (EXTRACT-POSITIONAL-FROM-KEYWORD-ARGS ARGS NUM-PARAMS)  types/validation.lisp
- - - - - - - - - - - - - - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - (%240-REMEMBER-SPELLING FORM SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - (%CT-EVAL-CALL FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%240-ENTRY NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%240-CALL ENTRY FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - (%240-TYPE-HAS-PROP FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - (%CT-TYPE-NAME SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-CANONICAL SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - - (%CT-UNMANGLED-HEAD SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - (%240-SUBSTITUTABLE FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE= A B)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (%CT-CANONICAL SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (TYPE-EQUAL-P T1 T2)  types/validation.lisp
- - - - - - - - - - - - - - - - - - - - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-CANONICAL SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TYPE-SPEC-OF FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-BOOLEAN FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - (%CT-EVAL-COND FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-BOOLEAN FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - (%CT-EVAL-LET FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - (%CT-ARITH NAME ARGS)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-COMPARE NAME ARGS)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-EQUAL A B)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-TYPE= A B)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TYPE= A B)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-TYPE-OF FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-LOOKUP-VAR SYM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-SIZEOF FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-LOOKUP-VAR SYM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-SPEC-OF FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-STORAGE-HANDLE-P SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - - (%CT-UNMANGLED-HEAD SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-NAME SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-MODULE)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-GENERATED-PREDICATE-TARGET NAME)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-ENUMERATION NAME)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-GENERATED-PREDICATE SYM ARG-FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-ENUMERATION NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - - - - - - - - - - (%CT-TYPE= A B)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - (%CT-PROPERTY FORM)  analysis/compile-time.lisp
- - - - - - - - - - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-LOOKUP-VAR SYM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-ARG FORM WHO)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-CANONICAL SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%CT-TYPE-NAME SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - - - (%PARSE-CT-LITERAL VALUE)  macros.lisp [See above]
- - - - - - - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - - (MICROFLOAT-BLOCK-P TYPE)  macros.lisp [See above]
- - - - - - - - - - - - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [See above]
- - - - - - - - - - - - - (BASE-TYPE-OF TYPE-NAME)  types/hierarchy.lisp
- - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER-BASE SPEC)  types/validation.lisp
- - - - - - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [RECURSION]
- - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - (EXTRACT-POSITIONAL-FROM-KEYWORD-ARGS ARGS NUM-PARAMS)  types/validation.lisp [See above]
- - - - - - - - - - - - - (VALIDATE-TEMPLATE-ARG ARG TYPE NAME)  types/validation.lisp [See above]
- - - - - - - - - - - - (%TYPE-ACCESSOR-FORM-P SPEC)  types/hierarchy.lisp [See above]
- - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - (COMPUTE-RECORD-LAYOUT MEMBERS)  structs.lisp
- - - - - - - - - - (GET-NATIVE-SIZE TYPE-SPEC)  structs.lisp [See above]
- - - - - - - - - (COMPUTE-NATIVE-LAYOUT MEMBERS)  structs.lisp
- - - - - - - - - - (GET-NATIVE-BASE-ALIGNMENT TYPE-SPEC)  structs.lisp [See above]
- - - - - - - - - - (GET-NATIVE-SIZE TYPE-SPEC)  structs.lisp [See above]
- - - - - - - - - - (CALCULATE-NATIVE-PADDING CURRENT-OFFSET ALIGNMENT)  structs.lisp
- - - - - - - - - (ENSURE-STRUCT-LLVM-TYPE NAME)  structs.lisp [See above]
- - - - - - - - (REGISTER-BUILTIN-HARDWARE-PROFILES)  mma.lisp
- - - - - - - - - (REGISTER-HARDWARE-PROFILE NAME PROPLIST)  hardware-profile.lisp
- - - - - - - - - - (%HP-VALIDATE-VALUE PROFILE-NAME KEY TYPE RAW)  hardware-profile.lisp
- - - - - - - - - - - (%HP-UNQUOTE V)  hardware-profile.lisp
- - - - - - - - - - - (%HP-PARSE-SIZE V)  hardware-profile.lisp
- - - - - - - - - - - (%HP-3-POS-INTS-P X)  hardware-profile.lisp
- - - - - - - (%220-REGISTER-BUILTIN-HANDLE-ALIASES)  compiler.lisp
- - - - - - - (%224-REGISTER-BUILTIN-COMPLEX)  compiler.lisp
- - - - - - - - (%224-INSTALL-STRUCT-OPERATOR-DISPATCH)  analysis/ops.lisp
- - - - - - - - - (%224-TRY-STRUCT-OPERATOR OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - - - - - - (%224-STRUCT-OPERATOR-FUNCTION FAMILY WORD KINDS)  analysis/ops.lisp
- - - - - - (INITIALIZE-DEBUG-CONTEXT MODULE DI-BUILDER FILEPATH) :CRISP.MAIN  main.lisp
- - - - - - (%COMPILE-FILES-SINGLE-PASS FILES MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT) :CRISP.MAIN  main.lisp
- - - - - - - (%230-RESET-PARAMETERS)  reader.lisp [See above]
- - - - - - - (%193-WITH-READ-FILE (PATH) &BODY BODY)  reader.lisp
- - - - - - - - (%193-NEWLINE-OFFSETS PATH)  reader.lisp
- - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [See above]
- - - - - - - (%230-CHECK-DEFINES-USED)  reader.lisp
- - - - - - - - (%230-PARSED-DEFINES)  reader.lisp
- - - - - - - - - (%230-FAIL FMT &REST ARGS)  reader.lisp
- - - - - - - - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]
- - - - - - (%READ-CRISP-FORMS FILES) :CRISP.MAIN  main.lisp
- - - - - - - (%230-RESET-PARAMETERS)  reader.lisp [See above]
- - - - - - - (%193-WITH-READ-FILE (PATH) &BODY BODY)  reader.lisp [See above]
- - - - - - (GENERATE-LOCATION-MAP FORMS)  analysis/core.lisp
- - - - - - - (WALK-AND-MAP-LOCATIONS EXPR LOCATION MAP COUNTER)  analysis/core.lisp
- - - - - - - - (WALK-AND-MAP-LOCATIONS EXPR LOCATION MAP COUNTER)  analysis/core.lisp [RECURSION]
- - - - - - (COMPILE-MODULE FORMS MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp
- - - - - - - (%230-CHECK-DEFINES-USED)  reader.lisp [See above]
- - - - - - - (%INJECT-SHADOW-STRUCT-FORMS FORMS)  autodiff.lisp
- - - - - - - - (%COLLECT-STRUCT-NAMES-FROM-FORMS FORMS)  autodiff.lisp
- - - - - - - - (%GENERATE-SHADOW-DEF-STRUCT-FORM DEF-STRUCT-FORM &OPTIONAL STRUCT-NAME-SET)  autodiff.lisp [See above]
- - - - - - - (ANALYZE-SIGNATURES-PASS FORMS)  analysis/core.lisp
- - - - - - - - (%PRE-REGISTER-DIFFERENTIABLE-FNS FORMS &OPTIONAL RECORD-INFO)  analysis/core.lisp
- - - - - - - - - (%240-PRE-REGISTER-FORMS FORMS)  analysis/compile-time.lisp
- - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - (%240-ENTRY NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - (%240-DEFINE-CT-FUNCTION FORM)  analysis/compile-time.lisp
- - - - - - - - - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - (%CT-GENERATED-PREDICATE-TARGET NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - (%240-NAMES-TYPE-P NAME)  analysis/compile-time.lisp
- - - - - - - - - - - - (%CT-CRISP-TYPE SPEC)  analysis/compile-time.lisp
- - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - (%CT-ENUMERATION NAME)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - (%240-KIND-NAME KIND)  analysis/compile-time.lisp [See above]
- - - - - - - - - - (%240-PRE-REGISTER-FORMS FORMS)  analysis/compile-time.lisp [RECURSION]
- - - - - - - - - (%SCAN-FORMS-FOR-RECORD-INFO FORMS)  autodiff.lisp
- - - - - - - - - (%EXTRACT-FN-BODY-AND-DECLARATIONS BODY-AND-LOC)  analysis/core.lisp [See above]
- - - - - - - - - (%LAMBDA-LIST-GENERIC-P PARAMS)  analysis/core.lisp
- - - - - - - - - (%FN-NAME-IS-GRAD-P NAME)  autodiff.lisp [See above]
- - - - - - - - - (PARSE-FUNCTION-DECLARATIONS PARAMS DECLARATIONS)  environment.lisp [See above]
- - - - - - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - (%ACTIVE-SCALAR-PARAM-SET PARAMS BODY-FORMS)  autodiff.lisp [See above]
- - - - - - - - - (%COUNT-ACTIVE-CONTRIBUTIONS PD-TYPE SYM ACTIVE-SET &OPTIONAL RECORD-INFO)  autodiff.lisp [See above]
- - - - - - - - - (%CRISP-FUNCTION-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - (%HAS-TENSOR-DIFF-PARAM-P ENV)  autodiff.lisp [See above]
- - - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - - (%REGISTER-HOF-ENTRY NAME TYPE-DESC PARAMS FN-PARAM-IDX FN-PARAM-SYM FLOAT-PARAM-SYMS CLEAN-BODY N-FLOAT-PARAMS N-RETURN)  analysis/core.lisp [See above]
- - - - - - - - - (%REGISTER-STANDARD-DIFFERENTIABLE-ENTRY NAME TYPE-DESC N-FLOAT-PARAMS N-RETURN &KEY OPTIMISTIC-P)  analysis/core.lisp
- - - - - - - - - (%PRE-REGISTER-DIFFERENTIABLE-FNS FORMS &OPTIONAL RECORD-INFO)  analysis/core.lisp [RECURSION]
- - - - - - - - - (%DETECT-HOF-PARAM-VIA-FUNCALL PARAMS FN-BODY)  analysis/core.lisp [See above]
- - - - - - - - (WALK-CODE-FORMS FORMS VISITOR-FN)  analysis/core.lisp
- - - - - - - - - (VISIT-TOPLEVEL-FORM FORM LOCATION VISITOR-FN)  analysis/core.lisp [See above]
- - - - - - - - (REGISTER-FUNCTION-SIGNATURE FORM LOCATION)  environment.lisp [See above]
- - - - - - - - (SHALLOW-ANALYZE-BODY FORMS)  analysis/core.lisp [See above]
- - - - - - - - (%SCAN-GENERIC-DEFAULT-SCRATCH FN-NAME)  analysis/core.lisp [See above]
- - - - - - - - (%PRE-REGISTER-HOF-TEMPLATES)  analysis/core.lisp [See above]
- - - - - - - - (INFER-PARAM-UNIFORMITY)  analysis/core.lisp
- - - - - - - - - (%UNI-TOPO-ORDER NODES)  analysis/core.lisp
- - - - - - - - - (%UNI-PARAM-NAMES PARAMS)  analysis/core.lisp
- - - - - - - - - (%UNI-ANALYZE FORM ENV)  analysis/core.lisp
- - - - - - - - - - (%UNI-BUILTIN-STATE OP)  analysis/core.lisp
- - - - - - - - - - (%UNI-ANALYZE FORM ENV)  analysis/core.lisp [RECURSION]
- - - - - - - - - - (%UNI-ANALYZE-LET FORM ENV)  analysis/core.lisp
- - - - - - - - - - - (%UNI-ANALYZE FORM ENV)  analysis/core.lisp [RECURSION]
- - - - - - - - - - (%UNI-COMBINE STATES)  analysis/core.lisp
- - - - - - - - - - (%UNI-PARAM-NAMES PARAMS)  analysis/core.lisp [See above]
- - - - - - - - - - (%UNI-CONTRIBUTE CALLEE PARAM-NAME STATE)  analysis/core.lisp
- - - - - - - - - - - (%UNI-COMBINE STATES)  analysis/core.lisp [See above]
- - - - - - - (FINALIZE-STRUCT-DEFINITIONS)  structs.lisp
- - - - - - - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY
                                                                    STRUCT))  structs.lisp [See above]
- - - - - - - (PROPAGATE-IMPLICIT-ARGUMENTS)  analysis/core.lisp
- - - - - - - - (%193-COMPUTE-MAY-DIE-FUNCTIONS)  analysis/core.lisp
- - - - - - - - - (%193-BODY-DIES-DIRECTLY-P BODY)  compiler.lisp
- - - - - - - - - - (%193-DIE-SYMBOL-P SYM)  compiler.lisp
- - - - - - - (COMPILE-FORMS-PASS FORMS MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp
- - - - - - - - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [See above]
- - - - - - - - (WALK-CODE-FORMS FORMS VISITOR-FN)  analysis/core.lisp [See above]
- - - - - - - (RESOLVE-TMA-DESCRIPTORS)  analysis/core.lisp
- - - - - - - - (%RESOLVE-TMA-LOAD-DESCRIPTORS)  analysis/core.lisp
- - - - - - - - - (RESOLVE-TMA-DESCRIPTORS-BASE)  analysis/core.lisp
- - - - - - - - - - (%FN-IS-KERNEL-P FN-NAME)  analysis/core.lisp
- - - - - - - - - - (%TMA-RESOLVE-REF FN UNAME KIND &OPTIONAL VISITED)  analysis/core.lisp
- - - - - - - - - - - (%TMA-CLASSIFY FN SYM KIND)  analysis/core.lisp
- - - - - - - - - - - - (%FN-EXPLICIT-PARAMS FN-NAME)  analysis/core.lisp
- - - - - - - - - - - - - (%FN-IS-KERNEL-P FN-NAME)  analysis/core.lisp [See above]
- - - - - - - - - - - - (%FN-IS-KERNEL-P FN-NAME)  analysis/core.lisp [See above]
- - - - - - - - - - - (%TMA-DOWNSTREAM-CARRIER FN UNAME)  analysis/core.lisp
- - - - - - - - - - - - (%FN-CARRIES-DESCRIPTOR-P FN-NAME UNAME)  analysis/core.lisp
- - - - - - - - - - - (%TMA-RESOLVE-REF FN UNAME KIND &OPTIONAL VISITED)  analysis/core.lisp [RECURSION]
- - - - - - - - - - - (%FN-EXPLICIT-PARAMS FN-NAME)  analysis/core.lisp [See above]
- - - - - - - - - - (%KERNEL-PARAM-CONTIGUOUS-TERM KERNEL SYM)  analysis/core.lisp
- - - - - - - - - (%198-TMA-SPLIT DIMS ELEM-BYTES)  analysis/control.lisp
- - - - - - - - - (%198-ELEM-BYTES ELEM)  analysis/control.lisp
- - - - - - - - (%FN-IS-KERNEL-P FN-NAME)  analysis/core.lisp [See above]
- - - - - - - - (%TMA-RESOLVE-REF FN UNAME KIND &OPTIONAL VISITED)  analysis/core.lisp [See above]
- - - - - - - - (%KERNEL-PARAM-CONTIGUOUS-TERM KERNEL SYM)  analysis/core.lisp [See above]
- - - - - - - (CHECK-FOR-RECURSION-CYCLES)  analysis/core.lisp
- - - - - - - - (DETECT-CYCLE-FROM-NODE NODE VISITED VISITING)  analysis/core.lisp
- - - - - - - - - (DETECT-CYCLE-FROM-NODE NODE VISITED VISITING)  analysis/core.lisp [RECURSION]
- - - - - - - (%HP-CHECK-ALL-SHARED-MEMORY)  hardware-profile.lisp
- - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - (%HP-CHECK-SHARED-MEMORY KERNEL-NAME PROFILE)  hardware-profile.lisp
- - - - - - - - - (%HP-KERNEL-SHARED-BYTES KERNEL-NAME)  hardware-profile.lisp
- - - - - - - - - - (GENERATE-IMPLICIT-SIGNATURE SIG DECLARED-PARAMS)  metadata.lisp
- - - - - - - - - - - (GET-PHYSICAL-WIDTH TYPE)  metadata.lisp
- - - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - (%USER-RECORD-TYPE-P TYPE-SPEC)  metadata-val.lisp
- - - - - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - - - (%ENUMERATE-PHYSICAL-TYPES TYPE-SPEC)  metadata-val.lisp
- - - - - - - - - - - - - (%PHYSICAL-ARRAY-SPLIT TYPE-SPEC)  metadata-val.lisp
- - - - - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - - - (%ENUMERATE-PHYSICAL-TYPES TYPE-SPEC)  metadata-val.lisp [RECURSION]
- - - - - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - - - - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - - - - (%PHYSICAL-ARRAY-SPLIT TYPE-SPEC)  metadata-val.lisp [See above]
- - - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp
- - - - - - - - - - - (%HOST-VISIBLE-TYPE TYPE-SPEC)  metadata.lisp
- - - - - - - - - - - - (%220-NAME-TEMPLATE-ALIAS-APPLICATIONS SPEC)  metadata.lisp
- - - - - - - - - - - - - (%220-TEMPLATE-ALIAS-APPLICATION-P SPEC)  environment.lisp [See above]
- - - - - - - - - - - - - (%220-EXPAND-SPECIALIZATIONS SPEC)  metadata.lisp
- - - - - - - - - - - - - - (%220-TEMPLATE-ALIAS-APPLICATION-P SPEC)  environment.lisp [See above]
- - - - - - - - - - - - - - (%220-EXPAND-SPECIALIZATIONS SPEC)  metadata.lisp [RECURSION]
- - - - - - - - - - - - - - (%220-EXPAND-TEMPLATE-ALIAS-APPLICATION SPEC)  environment.lisp [See above]
- - - - - - - - - - - - - (%220-SPECIALIZATION-NAME SPEC)  metadata.lisp
- - - - - - - - - - - - - - (%240-RESOLVE-CALLS SPEC)  analysis/compile-time.lisp [See above]
- - - - - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - - (%HP-SCRATCH-ELEM-BYTES ELEM-TYPE)  hardware-profile.lisp
- - - - - - - - (%HP-REPORT-SHARED-MEMORY KERNEL-NAME PROFILE)  hardware-profile.lisp
- - - - - - - - - (%HP-KERNEL-SHARED-BYTES KERNEL-NAME)  hardware-profile.lisp [See above]
- - - - - - - - (%HP-REPORT-REGISTER-OCCUPANCY KERNEL-NAME PROFILE)  hardware-profile.lisp
- - - - - - - - - (%KERNEL-REGISTERS-PER-THREAD KERNEL-NAME)  mma.lisp [See above]
- - - - - - - - - (%HP-LOCAL-SIZE-DIMS LOCAL-SIZE-DECL)  hardware-profile.lisp [See above]
- - - - - - - - (%SPV-DECIDE-REGISTER-MODE KERNEL-NAME PROFILE)  mma.lisp
- - - - - - - - - (%HP-REGISTER-MODES &OPTIONAL (PROFILE
                                                 (ACTIVE-HARDWARE-PROFILE)))  hardware-profile.lisp
- - - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - (%SPV-KERNEL-REGISTER-DEMAND KERNEL-NAME)  mma.lisp [See above]
- - - - - - (%LINK-BITCODE-FILE MODULE PATH) :CRISP.MAIN  main.lisp
- - - - - - (%EMIT-TARGET-OUTPUT TARGET-BACKEND MODULE FILEPATH DEBUG-P) :CRISP.MAIN  main.lisp
- - - - - - - (%OUTPUT-BASE-NAME FILEPATH) :CRISP.MAIN  main.lisp
- - - - - - - (COMPILE-TO-SPIRV MODULE OUTPUT-PATH &KEY DEBUG-P)  compiler.lisp
- - - - - - - - (%REMOVE-DEAD-ARRAY-RETURNING-FUNCTIONS MODULE)  compiler.lisp
- - - - - - - - - (LLVM-TYPE-KIND-IS-ARRAY? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp
- - - - - - - - (%MODULE-USES-NATIVE-BUILTIN-P MODULE)  codegen.lisp
- - - - - - - - (%MODULE-USES-ASYNC-COPY-BUILTIN-P MODULE)  codegen.lisp
- - - - - - - - (%EMIT-OPENCL-VERSION-METADATA MODULE)  codegen.lisp
- - - - - - - - (INJECT-SPIR-KERNEL-METADATA IR-TEXT)  compiler.lisp
- - - - - - - - - (FIND-SPIR-KERNELS IR-TEXT)  compiler.lisp
- - - - - - - - - - (%EXTRACT-SPIR-KERNEL-INFO IR-TEXT KERNEL-POS)  compiler.lisp
- - - - - - - - - (%MAX-METADATA-ID IR-TEXT)  compiler.lisp
- - - - - - - - - (EXTRACT-KERNEL-PARAMS IR-TEXT FUNC-START FUNC-END)  compiler.lisp
- - - - - - - - - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp [See above]
- - - - - - - - - (GENERATE-KERNEL-METADATA PARAMS METADATA-ID-BASE)  compiler.lisp
- - - - - - - - - - (IR-TYPE-TO-OPENCL-METADATA IR-TYPE)  compiler.lisp
- - - - - - - - (%RUN-OPT-PIPELINE INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)  compiler.lisp
- - - - - - - - - (%RUN-PASSES-IN-PROCESS INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)  compiler.lisp
- - - - - - - - - - (%MAKE-TARGET-MACHINE-FOR-MODULE MODULE)  compiler.lisp
- - - - - - - - - - - (%ENSURE-NVPTX-TARGET-INITIALIZED)  compiler.lisp
- - - - - - - - - (%LL-HAS-SPIRV-ILLEGAL-INT-P LL-FILE)  compiler.lisp
- - - - - - - - (%INJECT-CACHE-CONTROL-DECORATIONS LL-PATH)  compiler.lisp
- - - - - - - - - (%CACHE-CONTROL-SPEC)  codegen.lisp [See above]
- - - - - - - - - (SPLIT-STRING STRING DELIMITER)  mangling.lisp [See above]
- - - - - - - - (%APPLY-CACHE-HINTS-TO-LL LL-PATH BACKEND)  compiler.lisp
- - - - - - - - - (%LL-READ-LINES PATH)  compiler.lisp
- - - - - - - - - (%LL-KERNELS-WITH-CACHE-ENTRIES LINES)  compiler.lisp
- - - - - - - - - - (%LL-DEFINE-INFO LINE)  compiler.lisp
- - - - - - - - - - - (%LL-SPLIT-TOP-LEVEL-COMMAS S)  compiler.lisp
- - - - - - - - - (%RUN-PASSES-IN-PROCESS INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)  compiler.lisp [See above]
- - - - - - - - - (%LL-MAX-METADATA-ID LINES)  compiler.lisp
- - - - - - - - - (%SPV-CACHE-CONTROLS KIND INTENT)  compiler.lisp
- - - - - - - - - (%LL-DEFINE-INFO LINE)  compiler.lisp [See above]
- - - - - - - - - (%LL-POINTER-ROOTS NAME DEFS PARAMS MEMO)  compiler.lisp
- - - - - - - - - - (%LL-POINTER-ROOTS NAME DEFS PARAMS MEMO)  compiler.lisp [RECURSION]
- - - - - - - - - (%PTX-HINTED-LOAD-LINES RESULT TYPE PTR INTENT PREFETCH READONLY TAIL COUNTER)  compiler.lisp
- - - - - - - - - - (%LL-TYPE-SHAPE TYPE)  compiler.lisp
- - - - - - - - - - (%PTX-ELEM-ASM ELEM)  compiler.lisp
- - - - - - - - - - (%LL-ALIGN-OF TAIL)  compiler.lisp
- - - - - - - - - - (%PTX-CACHE-OP KIND INTENT PREFETCH READONLY LANES SUFFIX)  compiler.lisp
- - - - - - - - - - - (%PTX-TARGET-SM)  compiler.lisp
- - - - - - - - - - - - (PTX-COMPUTE-CAPABILITY-STRING)  types/registry.lisp
- - - - - - - - - - - - - (%ARCH-HAS-PREFIX-P ARCH PREFIX)  types/registry.lisp [See above]
- - - - - - - - - - - - - (%ARCH-NAME-STRING ARCH)  types/registry.lisp [See above]
- - - - - - - - - - (%PTX-POLICY-WRAP POLICY-P BODY)  compiler.lisp
- - - - - - - - - (%PTX-HINTED-STORE-LINES TYPE VALUE PTR INTENT TAIL COUNTER)  compiler.lisp
- - - - - - - - - - (%LL-TYPE-SHAPE TYPE)  compiler.lisp [See above]
- - - - - - - - - - (%PTX-ELEM-ASM ELEM)  compiler.lisp [See above]
- - - - - - - - - - (%LL-ALIGN-OF TAIL)  compiler.lisp [See above]
- - - - - - - - - - (%PTX-CACHE-OP KIND INTENT PREFETCH READONLY LANES SUFFIX)  compiler.lisp [See above]
- - - - - - - - - - (%PTX-POLICY-WRAP POLICY-P BODY)  compiler.lisp [See above]
- - - - - - - - (RESOLVE-TOOL-EXECUTABLE TOOL-BASE)  compiler.lisp
- - - - - - - - - (CRISP-INSTALL-ROOT)  compiler.lisp
- - - - - - - - (RUN-TOOL-COMMAND ARGS &KEY (LOG-PREFIX ))  compiler.lisp
- - - - - - - - (%LL-USES-FP16-ATOMIC-FADD-P LL-PATH)  compiler.lisp
- - - - - - - - (%175-LL-USES-FLOAT-ATOMIC-MINMAX-P LL-PATH)  compiler.lisp
- - - - - - - - (%MODULE-USES-COOP-MATRIX-P MODULE)  compiler.lisp
- - - - - - - - (%MODULE-USES-2D-BLOCK-IO-P MODULE)  compiler.lisp
- - - - - - - - (%MODULE-USES-SUBGROUP-MMA-P MODULE)  compiler.lisp
- - - - - - - - (%MODULE-USES-SPLIT-BARRIER-P MODULE)  compiler.lisp
- - - - - - - - (%MODULE-USES-BFLOAT-P MODULE)  compiler.lisp
- - - - - - - - (%225-MODULE-USES-BITREVERSE-P MODULE)  compiler.lisp
- - - - - - - - (%CACHE-CONTROL-SPEC)  codegen.lisp [See above]
- - - - - - - - (%LL-USES-CACHE-CONTROL-DECORATIONS-P LL-PATH)  compiler.lisp
- - - - - - - (COMPILE-TO-PTX MODULE OUTPUT-PATH &KEY (COMPUTE-CAPABILITY sm_80) DEBUG-P)  compiler.lisp
- - - - - - - - (%PTX-FINALIZE-LIBDEVICE MODULE)  codegen.lisp
- - - - - - - - - (%SET-NVVM-REFLECT-FTZ MODULE FTZ-P)  codegen.lisp
- - - - - - - - (%RUN-OPT-O3 INPUT-LL-FILE OUTPUT-LL-FILE)  compiler.lisp
- - - - - - - - - (%RUN-PASSES-IN-PROCESS INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)  compiler.lisp [See above]
- - - - - - - - (%APPLY-CACHE-HINTS-TO-LL LL-PATH BACKEND)  compiler.lisp [See above]
- - - - - - - - (RESOLVE-TOOL-EXECUTABLE TOOL-BASE)  compiler.lisp [See above]
- - - - - - - - (RUN-TOOL-COMMAND ARGS &KEY (LOG-PREFIX ))  compiler.lisp [See above]
- - - - - - - - (%LL-NEEDS-PTX84-P LL-FILE)  compiler.lisp
- - - - - - - - (%LL-NEEDS-PTX87-P LL-FILE)  compiler.lisp
- - - - - - - (PTX-COMPUTE-CAPABILITY-STRING)  types/registry.lisp [See above]
- - - - - - (%API-DIAGNOSTIC SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0)) :CRISP.MAIN  api.lisp [See above]
- - - - - - (%API-CONDITION-MESSAGE C) :CRISP.MAIN  api.lisp
- - - - - - (%GENERATE-FILE-METADATA FILEPATH GENERATED-OUTPUTS CAPTURED-FORMS) :CRISP.MAIN  main.lisp
- - - - - - - (%OUTPUT-BASE-NAME FILEPATH) :CRISP.MAIN  main.lisp [See above]
- - - - - - - (GENERATE-METADATA-FOR-FILE INPUT-PATH OUTPUT-PATH &KEY (OUTPUT-TARGETS
                                                                       NIL) (SOURCE-FILE
                                                                             NIL) (FORMS
                                                                                   NIL))  metadata.lisp
- - - - - - - - (EXTRACT-DEFINED-KERNELS FORMS)  metadata.lisp
- - - - - - - - (%ONLY-FORWARD-KERNELS NAMES)  metadata.lisp
- - - - - - - - (COLLECT-KERNEL-DEPENDENCIES KERNEL-NAMES)  metadata.lisp
- - - - - - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - - - - - (%220-TEMPLATE-ALIAS-APPLICATION-P SPEC)  environment.lisp [See above]
- - - - - - - - - (%220-NAME-TEMPLATE-ALIAS-APPLICATIONS SPEC)  metadata.lisp [See above]
- - - - - - - - (%BWD-FIXUP-DECLARED-TYPES BWD-K-NAME)  metadata.lisp
- - - - - - - - - (%BWD-RESOLVE-TYPE TYPE-SPEC &OPTIONAL NEW-ACCESS)  metadata.lisp
- - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - (SERIALIZE-ALIASES STREAM ALIASES-HASH)  metadata.lisp
- - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - (PRINT-WITHOUT-PACKAGES OBJ STREAM)  metadata.lisp
- - - - - - - - - (%HOST-VISIBLE-TYPE TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - (%220-EXPAND-SPECIALIZATIONS SPEC)  metadata.lisp [See above]
- - - - - - - - (SERIALIZE-STRUCTS STREAM STRUCTS-HASH)  metadata.lisp
- - - - - - - - - (%SERIALIZE-RECORDS STREAM STRUCTS-HASH)  metadata.lisp
- - - - - - - - - - (SORT-STRUCTS-BY-DEPENDENCY STRUCT-NAMES)  metadata.lisp
- - - - - - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - - (SORT-STRUCTS-BY-DEPENDENCY STRUCT-NAMES)  metadata.lisp [See above]
- - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - - - - - (%HP-SERIALIZE-ACTIVE-PROFILE STREAM)  hardware-profile.lisp
- - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - - (%HP-SELECTED-REGISTERS-PER-THREAD)  hardware-profile.lisp
- - - - - - - - (%230-SERIALIZE-PARAMETERS STREAM)  reader.lisp
- - - - - - - - (SERIALIZE-KERNELS OUTPUT-STREAM KERNEL-NAMES &KEY SOURCE OUTPUT-TARGETS)  metadata.lisp
- - - - - - - - - (GENERATE-PHYSICAL-SIGNATURE SIG-OR-PARAMS)  metadata.lisp
- - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - (%USER-RECORD-TYPE-P TYPE-SPEC)  metadata-val.lisp [See above]
- - - - - - - - - - (%PHYSICAL-ARRAY-SPLIT TYPE-SPEC)  metadata-val.lisp [See above]
- - - - - - - - - - (%ENUMERATE-PHYSICAL-TYPES TYPE-SPEC)  metadata-val.lisp [See above]
- - - - - - - - - (GENERATE-DECLARED-SIGNATURE SIG &OPTIONAL DECLARED-PARAMS)  metadata.lisp
- - - - - - - - - - (GENERATE-DECLARED-SIGNATURE-BASE SIG &OPTIONAL DECLARED-PARAMS)  metadata.lisp
- - - - - - - - - - - (GET-PHYSICAL-WIDTH TYPE)  metadata.lisp [See above]
- - - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - - (%HOST-VISIBLE-TYPE TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - - - - - - - (%SOA-LAYOUT-METADATA STRUCT-NAME)  metadata.lisp
- - - - - - - - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - - - (%SOA-LAYOUT-PLAN STRUCT-NAME)  structs.lisp [See above]
- - - - - - - - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - - - - - - - (%224-AOS-LAYOUT-METADATA STRUCT)  metadata.lisp
- - - - - - - - - - - - (%224-AOS-STRUCT-LAYOUT STRUCT)  structs.lisp [See above]
- - - - - - - - - - - - (STRIP-PACKAGE-QUALIFIERS TYPE-SPEC)  metadata.lisp [See above]
- - - - - - - - - - - (%REDUCTION-LAUNCH-INIT-FOR KERNEL-NAME PARAM-NAME)  metadata.lisp
- - - - - - - - - - (%208-PARAM-BLOCK-INFO TYPE)  metadata.lisp
- - - - - - - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - - - - - - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - - - - - - - - (GENERATE-IMPLICIT-SIGNATURE SIG DECLARED-PARAMS)  metadata.lisp [See above]
- - - - - - - - - (PRINT-WITHOUT-PACKAGES OBJ STREAM)  metadata.lisp [See above]
- - - - - - - - - (%MODULE-USES-CLUSTER-REACH-P)  metadata.lisp
- - - - - - - - - (%EFFECTIVE-CLUSTER-DIMS DISPATCH DECLARED)  analysis/control.lisp
- - - - - - - - - (%193-SERIALIZE-DIE-SITES STREAM)  metadata.lisp
- - - - - - - - - (%193-SERIALIZE-LOG-SITES STREAM)  metadata.lisp
- - - - - - - - - - (%193-LOG-CAPACITY-WORDS)  compiler.lisp [See above]
- - - - - - (%API-DIFFERENTIATE-KERNELS FILEPATH OUTPUT CAPTURED-FORMS GRAD-META-PATHS) :CRISP.MAIN  api.lisp
- - - - - - - (EXTRACT-DEFINED-KERNELS FORMS)  metadata.lisp [See above]
- - - - - - - (%ONLY-FORWARD-KERNELS NAMES)  metadata.lisp [See above]
- - - - - - - (%API-KERNELS-OF-METACRISP PATH) :CRISP.MAIN  api.lisp
- - - - - - - - (%API-READ-METACRISP PATH) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-METADATA-PACKAGE) :CRISP.MAIN  api.lisp
- - - - - - - - (%API-SECTION FORMS KEY) :CRISP.MAIN  api.lisp
- - - - - - - - (%API-PARAM DECL ALIASES RECORD-NAMES &KEY IMPLICIT) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-RESOLVE-TYPE TYPE ALIASES) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-TENSOR-TYPE-RANK TYPE) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-KW SYM) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-TYPE-ALIGN TYPE) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-ROLES KIND RANK FIRST LAST) :CRISP.MAIN  api.lisp
- - - - - - - - (%API-MARK-POINTER-SLOTS SLOTS PARAMS) :CRISP.MAIN  api.lisp
- - - - - - - - (%API-SLOT ENTRY &OPTIONAL ALIASES STRUCTS) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-RESOLVE-TYPE TYPE ALIASES) :CRISP.MAIN  api.lisp [See above]
- - - - - - - - - (%API-KW SYM) :CRISP.MAIN  api.lisp [See above]
- - - - - - - - - (%API-SIZE-ALIGN TYPE ALIASES STRUCTS) :CRISP.MAIN  api.lisp
- - - - - - - - - - (%API-RESOLVE-TYPE TYPE ALIASES) :CRISP.MAIN  api.lisp [See above]
- - - - - - - - - - (%API-KW SYM) :CRISP.MAIN  api.lisp [See above]
- - - - - - - - - - (%API-SIZE-ALIGN TYPE ALIASES STRUCTS) :CRISP.MAIN  api.lisp [RECURSION]
- - - - - - - - (%API-GEOMETRY K PARAMS) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-DECL-PLIST FORM) :CRISP.MAIN  api.lisp
- - - - - - - - - (%API-PARAM-REF SYM PARAMS) :CRISP.MAIN  api.lisp
- - - - - - - (%API-WRITE-KERNEL-METACRISP KERNEL PATH SOURCE OUTPUT-TARGETS) :CRISP.MAIN  api.lisp
- - - - - - - - (COLLECT-KERNEL-DEPENDENCIES KERNEL-NAMES)  metadata.lisp [See above]
- - - - - - - - (SERIALIZE-ALIASES STREAM ALIASES-HASH)  metadata.lisp [See above]
- - - - - - - - (SERIALIZE-STRUCTS STREAM STRUCTS-HASH)  metadata.lisp [See above]
- - - - - - - - (%HP-SERIALIZE-ACTIVE-PROFILE STREAM)  hardware-profile.lisp [See above]
- - - - - - - - (SERIALIZE-KERNELS OUTPUT-STREAM KERNEL-NAMES &KEY SOURCE OUTPUT-TARGETS)  metadata.lisp [See above]
- - - - - - (%API-KERNELS-OF-METACRISP PATH) :CRISP.MAIN  api.lisp [See above]
- - - - - - (%API-PAIR-ADJOINTS KERNELS) :CRISP.MAIN  api.lisp
- - - - - - (%API-READ-OCTETS PATH) :CRISP.MAIN  api.lisp
- - - - - - (%230-API-PARAMETERS META-PATHS) :CRISP.MAIN  api.lisp
- - - - - - - (%API-READ-METACRISP PATH) :CRISP.MAIN  api.lisp [See above]
- - - - - (%API-CONDITION-MESSAGE C) :CRISP.MAIN  api.lisp [See above]
- - - - - (%API-FLAG-WARNINGS SETTINGS) :CRISP.MAIN  api.lisp
- - - - - - (%API-DIAGNOSTIC SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0)) :CRISP.MAIN  api.lisp [See above]
- - - - - (%API-STDERR-DIAGNOSTICS TEXT) :CRISP.MAIN  api.lisp
- - - - - - (%API-DIAGNOSTIC SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0)) :CRISP.MAIN  api.lisp [See above]
- - (%HOIST-KERNEL-SOURCE-ARGS ARGS) :CRISP.MAIN  main.lisp
- - (PARSE-CLI-ARGS ARGS) :CRISP.MAIN  main.lisp
- - - (%FLAG-VALUE FLAGS PREFIX) :CRISP.MAIN  main.lisp
- - - (%PARSE-CHOICE-FLAG VALUE CHOICES DEFAULT LABEL EXPECTED) :CRISP.MAIN  main.lisp
- - - (%PARSE-IR-TARGET VALUE) :CRISP.MAIN  main.lisp
- - - (%PARSE-HOIST-TARGET VALUE) :CRISP.MAIN  main.lisp
- - - (INITIALIZE-COMPILER &KEY (LOG-LEVEL OFF) (RUNTIME-CHECKS NIL) (DIFFERENTIATE
                                                                      NIL) (MATH-PRECISION
                                                                            IEEE) (FORCE-MATH-PRECISION
                                                                                   NIL) (DENORMAL-HANDLING
                                                                                         PRESERVE) (HARDWARE-PROFILE
                                                                                                    NIL) (LOGGING-OUTPUT
                                                                                                          NIL) (LOGGING-SIZE
                                                                                                                NIL))  compiler.lisp [See above]
- - - (%193-PARSE-SIZE TEXT)  compiler.lisp
- - - (%RECONCILE-HOIST-TARGET TARGETS HOIST-NAME TARGET-NAME TARGET-KW) :CRISP.MAIN  main.lisp
- - (COMPILE-FILES FILES OUTPUT-FILE DEBUG-P SINGLE-PASS-P TARGETS METADATA-P HOIST-TARGETS &OPTIONAL BC-FILES) :CRISP.MAIN  main.lisp
- - - (INITIALIZE-DEBUG-CONTEXT MODULE DI-BUILDER FILEPATH) :CRISP.MAIN  main.lisp [See above]
- - - (%COMPILE-FILES-SINGLE-PASS FILES MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT) :CRISP.MAIN  main.lisp [See above]
- - - (%READ-CRISP-FORMS FILES) :CRISP.MAIN  main.lisp [See above]
- - - (GENERATE-LOCATION-MAP FORMS)  analysis/core.lisp [See above]
- - - (COMPILE-MODULE FORMS MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [See above]
- - - (LINK-FOREIGN-BITCODE MODULE BC-FILES) :CRISP.MAIN  main.lisp
- - - - (%LINK-BITCODE-FILE MODULE PATH) :CRISP.MAIN  main.lisp [See above]
- - - (%EMIT-TARGET-OUTPUT TARGET-BACKEND MODULE FILEPATH DEBUG-P) :CRISP.MAIN  main.lisp [See above]
- - - (PRINT-COMPILER-ERROR C FILENAME) :CRISP.MAIN  main.lisp
- - - (%GENERATE-FILE-METADATA FILEPATH GENERATED-OUTPUTS CAPTURED-FORMS) :CRISP.MAIN  main.lisp [See above]
- - - (%RUN-HOISTERS HOIST-TARGETS METACRISP-FILES) :CRISP.MAIN  main.lisp
- - - - (INVOKE-HOISTER HOIST-ID METACRISP-FILE) :CRISP.MAIN  main.lisp
- - - - - (GET-HOISTER-BINARY-PATH HOIST-ID) :CRISP.MAIN  main.lisp
- - - - - - (CRISP-INSTALL-ROOT)  compiler.lisp [See above]

- (%089-CHECK-DISPATCH-KEY K-DEF KEY EXPECTED-HEAD)  metadata-val.lisp

- (%089-DECL-STRATEGY= DECL-VALUE EXPECTED-STRATEGY)  metadata-val.lisp

- (%089-FIND-KERNEL METACRISP-PATH)  metadata-val.lisp

- (%175-APPLY-UNOP FN A)  analysis/ops.lisp

- (%175-VJP-ATOMIC-BINOP FORM CTX)  autodiff.lisp
- - (%ATOMIC-BINOP-PARTS EXPR)  analysis/ops.lisp
- - (%175-VJP-ATOMIC-LINEAR FORM CTX SIGN OP-NAME)  autodiff.lisp
- - - (%223-SOA-MEMBER-PLACE-PARTS PLACE)  autodiff.lisp
- - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - (%175-ATOMIC-PLACE-PARTS PLACE)  autodiff.lisp
- - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp
- - - - (%AD-WIDENING-CONVERSION-FORM-P EXPR)  autodiff.lisp [See above]
- - - - (%AD-VIEW-CONSTRUCTOR-P FORM)  autodiff.lisp
- - - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [RECURSION]

- (%175-VJP-ATOMIC-CAS FORM CTX)  autodiff.lisp

- (%175-VJP-ATOMIC-OP FORM CTX)  autodiff.lisp

- (%175-VJP-ATOMIC-REFUSE FORM CTX OP-NAME WHY)  autodiff.lisp

- (%175-VJP-GRID-REDUCE-ATOMIC FORM CTX)  autodiff.lisp
- - (%GRID-REDUCE-ATOMIC-PARTS EXPR)  analysis/ops.lisp
- - (%GRID-ATOMIC-OP-NAME FN)  analysis/ops.lisp
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]

- (%175-VJP-GRID-REDUCE-CAS FORM CTX)  autodiff.lisp
- - (%GRID-REDUCE-CAS-PARTS EXPR)  analysis/ops.lisp
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]

- (%175-VJP-GRID-REDUCE-LAST-MAN FORM CTX)  autodiff.lisp
- - (%GRID-REDUCE-LAST-MAN-PARTS EXPR)  analysis/ops.lisp
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]

- (%175-VJP-GRID-REDUCE-SECOND-STAGE FORM CTX)  autodiff.lisp
- - (%GRID-REDUCE-SECOND-STAGE-PARTS EXPR)  analysis/ops.lisp
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]

- (%175-VJP-REDUCE-WARP FORM CTX)  autodiff.lisp
- - (%DEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp
- - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp
- - - - (%FUNCTION-FORM-P X)  analysis/ops.lisp
- - (%177-VJP-DEPENDENT-REDUCTION FORM CTX &OPTIONAL LANE-FORM)  autodiff.lisp
- - - (%DEPENDENT-REDUCTION-VJP FORM)  analysis/ops.lisp
- - - (%REFUSE-DEPENDENT-AUTODIFF FORM)  analysis/ops.lisp

- (%175-VJP-REDUCE-WORKGROUP FORM CTX)  autodiff.lisp
- - (%DEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp [See above]
- - (%177-VJP-DEPENDENT-REDUCTION FORM CTX &OPTIONAL LANE-FORM)  autodiff.lisp [See above]

- (%181-STRIDED-SWEEP-FORM LID NG LS FOLD-AT)  analysis/ops.lisp

- (%188-TENSOR-GRAD-ELEM-TYPE TYPE-SPEC)  autodiff.lisp
- - (%PROMOTE-TO-FLOAT-ADJOINT TYPE-SPEC)  autodiff.lisp [See above]
- - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]

- (%189-DELTA-AT-CALLER-TYPE DELTA KIND ARG)  autodiff.lisp
- - (%189-CALLER-ADJ-DOUBLE-P ARG)  autodiff.lisp
- - - (%AD-PROMOTES-TO-DOUBLE-P TYPE-SPEC)  autodiff.lisp [See above]

- (%193-ASSERT-MESSAGE ARGS)  macros.lisp

- (%195-VJP-ATOMIC-LOAD FORM CTX)  autodiff.lisp

- (%195-VJP-ATOMIC-STORE FORM CTX)  autodiff.lisp
- - (%195-PLACE-ELEM-CATEGORY PLACE CTX)  autodiff.lisp
- - - (%AD-REPLAY-PLACE-SYM PLACE)  autodiff.lisp
- - - (%195-ELEM-CATEGORY-OF-TYPE TYPE-SPEC)  autodiff.lisp
- - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]

- (%200-VJP-CONSTRUCT-STRUCT FORM CTX)  autodiff.lisp

- (%200-VJP-SYNC-ARRIVE FORM CTX)  autodiff.lisp
- - (SYNC-WAIT HANDLE)  macros.lisp
- - - (ARRIVAL-SYNC-HANDLE-COUNTER OBJ)  macros.lisp
- - - (ARRIVAL-SYNC-HANDLE-COUNT OBJ)  macros.lisp

- (%200-VJP-SYNC-WAIT FORM CTX)  autodiff.lisp
- - (SYNC-ARRIVE HANDLE)  macros.lisp
- - - (ARRIVAL-SYNC-HANDLE-COUNTER OBJ)  macros.lisp [See above]

- (%201-VJP-LOOK-BACK-SCAN FORM CTX)  autodiff.lisp

- (%201-VJP-ORDERED-WORKGROUP-ID FORM CTX)  autodiff.lisp

- (%208-ANALYZE-LET EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%208-REWRITE-ACC-REINIT FORM)  mma.lisp
- - - (%208-REWRITE-ACC-REINIT FORM)  mma.lisp [RECURSION]
- - (ANALYZE-LET-WITH-TILE-EXPLOSION EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (%QINT-MMA-WALK FORM LEX ENV LOCATION)  mma.lisp
- - - - (%QINT-MMA-SRC-ELEM FORM LEX ENV)  mma.lisp
- - - - - (%QINT-MMA-SRC-ELEM FORM LEX ENV)  mma.lisp [RECURSION]
- - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - (%QINT-MMA-ELEM-OF-TYPE TYPE)  mma.lisp
- - - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - - (%CHECK-MMA-QINT-ROLES A B C LOCATION)  mma.lisp
- - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%ACCUM-KEY A B)  types/hierarchy.lisp
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (ACCUM-TYPE-OF A &OPTIONAL (B A))  types/hierarchy.lisp
- - - - - - (%ACCUM-KEY A B)  types/hierarchy.lisp [See above]
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%QINT-TYPE-DISPLAY TY)  mma.lisp
- - - - - - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - (BASE-TYPE-OF TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%QINT-MMA-WALK FORM LEX ENV LOCATION)  mma.lisp [RECURSION]
- - - - (%QINT-MMA-BINDING-ELEMS BINDINGS)  mma.lisp
- - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - (%EXPLODE-REGISTER-TILES LET-EXPR &OPTIONAL LOCATION CONTEXT)  mma.lisp
- - - - (%196-TILE-WARP-SHARES BINDINGS LOCATION)  mma.lisp
- - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp
- - - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp
- - - - - (%NORMALIZE-WARP-MASK MASK LOCATION)  mma.lisp
- - - - - (%WARP-MASK-UNQUOTE V)  mma.lisp
- - - - (%EXPLODE-REGISTER-TILES-BASE LET-EXPR &OPTIONAL LOCATION CONTEXT)  mma.lisp
- - - - - (%MMA-SCRATCH-TILE-DIMS-FROM-BINDINGS BINDINGS)  mma.lisp
- - - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - - (%WARP-GRID-FROM-BINDINGS BINDINGS CONTEXT LOCATION)  mma.lisp
- - - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - - - - (%NORMALIZE-WARP-MASK MASK LOCATION)  mma.lisp [See above]
- - - - - - (%WARP-MASK-UNQUOTE V)  mma.lisp [See above]
- - - - - - (%FRAG-MN-FOR-OPERAND OPERAND &OPTIONAL ELEM)  mma.lisp
- - - - - - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - - - - - (%ACC-FRAG-MN ELEM)  mma.lisp
- - - - - - (%WARP-GRID-DIMS N-WARPS M-FRAGS N-FRAGS)  mma.lisp
- - - - - (%REGISTER-TILE-ELEMS-FROM-BINDINGS BINDINGS)  mma.lisp
- - - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - - - - (%REGISTER-TILE-RING-INIT-FORM-P FORM)  mma.lisp
- - - - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - - - (%FRAG-MN-FOR-OPERAND OPERAND &OPTIONAL ELEM)  mma.lisp [See above]
- - - - - (%NORMALIZE-WARP-MASK MASK LOCATION)  mma.lisp [See above]
- - - - - (%WARP-MASK-UNQUOTE V)  mma.lisp [See above]
- - - - - (%REGISTER-TILE-FIT-CHECK M N LOCATION &OPTIONAL (ELEM 'FLOAT))  mma.lisp
- - - - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - - - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]
- - - - - - (%REGISTER-TILE-DIMS-MUST-DIVIDE M N LOCATION &OPTIONAL (FR 16) (FC
                                                                             8))  mma.lisp
- - - - - - (%HP-REGISTERS-PER-THREAD-DEFAULT &OPTIONAL (PROFILE
                                                         (ACTIVE-HARDWARE-PROFILE)))  hardware-profile.lisp
- - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - (%HP-REGISTER-MODES &OPTIONAL (PROFILE (ACTIVE-HARDWARE-PROFILE)))  hardware-profile.lisp [See above]
- - - - - (%VALIDATE-WARP-MASK MASK NFRAGS N-WARPS M N LOCATION &OPTIONAL DIVISOR)  mma.lisp
- - - - - - (%WARP-MASK-CONTIGUOUS-TRUE-P MASK)  mma.lisp
- - - - - (%RESOLVE-WORKGROUP-WARP-COUNT CONTEXT)  mma.lisp
- - - - - - (%HP-LOCAL-SIZE-DIMS LOCAL-SIZE-DECL)  hardware-profile.lisp [See above]
- - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - (%OPERAND-WARP-DIVISOR OPERAND)  mma.lisp
- - - - - (%REGISTER-TILE-FRAG-SYMS VAR COUNT)  mma.lisp
- - - - - (%REGISTER-TILE-RING-INIT-FORM-P FORM)  mma.lisp [See above]
- - - (%EXPAND-MATMUL-TILE-STRIDE-REGISTER-FORMS LET-EXPR LOCATION)  mma.lisp
- - - - (%MMTS-REGISTER-DIMS-MAP BINDINGS)  mma.lisp
- - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - (%MMA-SCRATCH-TILE-DIMS-FROM-BINDINGS BINDINGS)  mma.lisp [See above]
- - - (%217-LET-SWIZZLE-DECISIONS LET-EXPR)  mma.lisp
- - - - (%217-BLOCK-BARRIER-NAMES BINDINGS)  mma.lisp
- - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - (%217-BINDING-SHIFT BINDING)  mma.lisp
- - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - - (%217-SWIZZLE-SHIFT PITCH-BYTES TILE-BYTES)  mma.lisp
- - - - (%217-SCAN-USES FORM REFS TMA-BARRIERS)  mma.lisp
- - - - - (%217-TILE-REF-NAME FORM NAMES)  mma.lisp
- - - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - (ANALYZE-LET-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - (ANALYZE-LET-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - (%194-LANE-INDEX-FORM-P FORM)  analysis/control.lisp
- - - - - - (%194-LANE-INDEX-FORM-P FORM)  analysis/control.lisp [RECURSION]
- - - - - (%STRIP-EXECUTION-CONTEXT-DECLARES BODY-FORMS)  analysis/control.lisp
- - - - - (%CHECK-CONTEXT-DECLARATIONS DECL-SPECS LOCATION)  analysis/control.lisp
- - - - - - (%DECLARATION-SPEC-NAMED-P SPEC NAME)  analysis/control.lisp
- - - - - - (%REFUSE-MISPLACED-UNROLL LOCATION)  analysis/control.lisp
- - - - - (%TO-UNIFORM-FORM-P FORM)  analysis/control.lisp
- - - - - (%185-MAYBE-DIVMOD-NODE INIT-FORM BINDING-VARS ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - - (%185-ANALYZE-INT-OPERANDS OP-NAME A-FORM B-FORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - (%185-FLOAT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp
- - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - - - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp
- - - - - - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp [See above]
- - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - (ANALYZE-BODY-EXPRESSIONS BODY-LIST ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - (%217-TILE-REF-NAME FORM NAMES)  mma.lisp [See above]

- (%208-ANALYZE-RING-GET EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%TCGEN05-RING-TYPE-P TYPE-NAME)  mma.lisp
- - (%ENSURE-TCGEN05-ACC-TYPE M N ELEM)  mma.lisp
- - - (%TCGEN05-ACC-TYPE-NAME M N ELEM)  mma.lisp
- - - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - (ANALYZE-RING-GET-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%ANALYZE-TILE-RING-GET EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%MV-RESOLVE-SRC-TYPE SRC-TYPE)  analysis/core.lisp
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%MV-SOURCE-ADDR CANON)  analysis/structs.lisp [See above]
- - - - (%MV-SOURCE-ALIGN CANON)  analysis/structs.lisp
- - - - - (%MV-SOURCE-HEAD CANON)  analysis/structs.lisp [See above]
- - - - (%MV-RESULT-TENSOR-TYPE NEW-ELEM RANK ADDR ALIGN &OPTIONAL (CT LAST))  analysis/structs.lisp
- - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%MV-ROW-MAJOR-STRIDES EXTENTS)  analysis/structs.lisp [See above]

- (%208-ANALYZE-STORE-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%210-STORE-FRONT EXPR ENV CONTEXT LOCATION BASE AT-P)  mma.lisp
- - - (%210-SPLIT-TRANSFORMF KEYS)  mma.lisp
- - - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - - (%210-ACCUMULATOR-KIND SRC ENV CONTEXT LOCATION)  mma.lisp
- - - - (%208-SOURCE-TYPE SRC ENV CONTEXT LOCATION)  mma.lisp
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp
- - - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - - (%REGISTER-TILE-TYPE-P TYPE-NAME)  mma.lisp
- - - - (%MAP-ELEMENTS-FRAGMENT-FIELDS FRAG-TYPE)  analysis/control.lisp
- - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - - (%MAP-ELEMENTS-COOP-DIMS TY)  mma.lisp
- - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - (%MAP-ELEMENTS-CHECK-UNARY FN-FORM LOCATION)  mma.lisp
- - - - (%MAP-ELEMENTS-FN-NAME FN-FORM)  mma.lisp
- - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - (%199-VIA-TMA-P KEYS)  mma.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (%208-ANALYZE-STORE-TILE-AT EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%210-STORE-FRONT EXPR ENV CONTEXT LOCATION BASE AT-P)  mma.lisp [See above]

- (%208-ANALYZE-STORE-TILE-AT-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - (%208-SOURCE-TYPE SRC ENV CONTEXT LOCATION)  mma.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (%199-VIA-TMA-P KEYS)  mma.lisp [See above]
- - (%208-ANALYZE-TMA-STORE EXPR SRC CONVERT ENV CONTEXT LOCATION)  mma.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%199-CONVERT-ELEMENT CONVERT)  mma.lisp [See above]
- - - (%DECLARED-LOCAL-SIZE-DIMS DECLARATIONS)  analysis/core.lisp [See above]
- - - (%199-DESCRIPTOR-NAME DEST FN)  mma.lisp [See above]
- - - (%199-STAGE-NAME FN)  mma.lisp [See above]
- - - (%TCGEN05-CHECK-EPILOGUE-THREADS CONTEXT LOCATION)  mma.lisp
- - - - (%208-DECLARED-LOCAL-SIZE CONTEXT)  mma.lisp
- - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - (%TCGEN05-CHECK-EPILOGUE-THREADS CONTEXT LOCATION)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%TCGEN05-STORE-REWRITE-ORIGIN TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT ELEM)  mma.lisp
- - - (%MAP-ELEMENTS-CALL FN-FORM ARG-FORM)  mma.lisp
- - - - (%MAP-ELEMENTS-FN-NAME FN-FORM)  mma.lisp [See above]
- - - (%196-WRAP-CONVERSION CONVERT FORM)  mma.lisp
- - - (%STORE-FRAG-ELEM-CAST ELEM FORM)  mma.lisp
- - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - (ANALYZE-STORE-TILE-AT-MMA EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (%199-VIA-TMA-P KEYS)  mma.lisp [See above]
- - - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - - (%199-ANALYZE-TMA-STORE EXPR SRC CONVERT ENV CONTEXT LOCATION)  mma.lisp
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - - (%199-CONVERT-ELEMENT CONVERT)  mma.lisp [See above]
- - - - (%DECLARED-LOCAL-SIZE-DIMS DECLARATIONS)  analysis/core.lisp [See above]
- - - - (%199-DESCRIPTOR-NAME DEST FN)  mma.lisp [See above]
- - - - (%199-STAGE-NAME FN)  mma.lisp [See above]
- - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - (%WGMMA-STORE-REWRITE-ORIGIN TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT)  mma.lisp
- - - - (%196-WRAP-CONVERSION CONVERT FORM)  mma.lisp [See above]
- - - (%196-REFUSE-CONVERTED-NON-ACCUMULATOR OP CONVERT SRC-TYPE LOCATION)  mma.lisp
- - - (ANALYZE-STORE-TILE-AT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - (%REFUSE-PER-OPERATION-CACHE OP-NAME KEY-ARGS LOCATION)  analysis/control.lisp
- - - - (%TLC-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp
- - - - - (%194-NOTE KIND NAME LOCATION &OPTIONAL NESTED)  analysis/control.lisp [See above]
- - - - (%WARP-SPEC-CHECK-BLOCK-ONLY OP-NAME MODE LOCATION)  analysis/control.lisp
- - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp
- - - - (ASYNC-BARRIER-MODE-OF BARRIER-FORM)  analysis/control.lisp [See above]
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%EXPAND-STORE-TILE-AT-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - (%TLC-TRANSPOSE-PERMUTATION N TRANSPOSE-FORM LOCATION)  analysis/control.lisp
- - - - - (%TLC-SOURCE-COORD-EXPRS N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)  analysis/control.lisp
- - - - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp
- - - - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp

- (%208-ANALYZE-STORE-TILE-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - (%208-SOURCE-TYPE SRC ENV CONTEXT LOCATION)  mma.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (%TCGEN05-CHECK-EPILOGUE-THREADS CONTEXT LOCATION)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%TCGEN05-STORE-REWRITE-ORIGIN TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT ELEM)  mma.lisp [See above]
- - (ANALYZE-STORE-TILE-MMA EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (%210-PAIRS-ONLY-DEST-P DEST CONTEXT LOCATION)  mma.lisp
- - - - (%210-EVEN-COLUMNS-NAMES DECLARATIONS)  mma.lisp
- - - - (%KERNEL-PARAM-CONTIGUOUS-TERM KERNEL SYM)  analysis/core.lisp [See above]
- - - (ANALYZE-STORE-TILE-MMA-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - - (%WGMMA-STORE-REWRITE TILE DEST TILE-ID N &OPTIONAL CONVERT)  mma.lisp
- - - - - (%WGMMA-STORE-REWRITE-ORIGIN TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT)  mma.lisp [See above]
- - - - (%REGISTER-TILE-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]
- - - - (%196-REFUSE-CONVERTED-NON-ACCUMULATOR OP CONVERT SRC-TYPE LOCATION)  mma.lisp [See above]
- - - - (ANALYZE-STORE-TILE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - (ANALYZE-STORE-TILE-AT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]

- (%210-REPLACE-STORE-SOURCE SRC-FORM NEW)  mma.lisp

- (%212-VOTE-NODE-P NODE)  analysis/core.lisp

- (%217-SWIZZLE-OFFSET OFF S)  mma.lisp

- (%224-READ-PRELUDE RELATIVE)  compiler.lisp

- (%224-SC-BINDINGS BINDINGS ENV ENV2)  autodiff.lisp
- - (%224-SC-PROJ E M ENV)  autodiff.lisp
- - - (%224-SC-GIVE-UP WHY &REST ARGS)  autodiff.lisp
- - - (%224-SC-ACCESSOR MEMBER)  autodiff.lisp
- - - - (%SOA-ACCESSOR-SYMBOL MEMBER-NAME)  analysis/structs.lisp
- - - (%224-SC-NAME= SYM NAME)  autodiff.lisp
- - - (%224-SC-SCAL FORM ENV)  autodiff.lisp
- - - - (%224-SC-GIVE-UP WHY &REST ARGS)  autodiff.lisp [See above]
- - - - (%224-SC-SCAL FORM ENV)  autodiff.lisp [RECURSION]
- - - - (%224-SC-KIND E ENV)  autodiff.lisp
- - - - - (%224-SC-MEMBERS INSTANCE-OR-HEAD)  autodiff.lisp
- - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%208-SC-MAKE-INSTANCE S E)  autodiff.lisp
- - - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - - (%208-SC-INSTANCE TYPE TBIND)  autodiff.lisp
- - - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - - - (%224-CANONICALIZE-INSTANCE-TYPES TYPE)  autodiff.lisp
- - - - - - - - (%224-ENSURE-STRUCT-INSTANCE TYPE)  autodiff.lisp [See above]
- - - - - - - - (%224-ENSURE-SHADOW-STRUCT STRUCT-SYM)  autodiff.lisp [See above]
- - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%224-SC-KIND E ENV)  autodiff.lisp [RECURSION]
- - - - - (%224-SC-LET-ENV BINDINGS ENV)  autodiff.lisp
- - - - - - (%224-SC-KIND E ENV)  autodiff.lisp [RECURSION]
- - - - - - (%224-SC-FRESH BASE)  autodiff.lisp
- - - - - - (%208-SC-MULTI-BINDING-P B)  autodiff.lisp
- - - - - - (%208-SC-VALUE-KINDS E ENV)  autodiff.lisp
- - - - - - - (%224-SC-KIND E ENV)  autodiff.lisp [RECURSION]
- - - - - - - (%224-SC-OPERATOR-FN-FOR E KINDS)  autodiff.lisp
- - - - - - - - (%224-SC-FAMILY INSTANCE)  autodiff.lisp
- - - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - - - - (%224-SC-OPERATOR-FN OP NARGS STRUCT-FLAGS)  autodiff.lisp
- - - - - - - - - (%224-STRUCT-OPERATOR-FUNCTION FAMILY WORD KINDS)  analysis/ops.lisp [See above]
- - - - - - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp
- - - - - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - - - (%208-SC-FN-RETURN-TYPES TD)  autodiff.lisp
- - - - - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - - - (%208-SC-BIND-TPARAMS TD ARGS ENV)  autodiff.lisp
- - - - - - - - (%224-SC-FN-SIGNATURE TD)  autodiff.lisp
- - - - - - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - - - - (%224-SC-KIND E ENV)  autodiff.lisp [RECURSION]
- - - - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - - - (%223-TREE-MENTIONS-P SYM FORM)  autodiff.lisp
- - - - - - - - - (%223-TREE-MENTIONS-P SYM FORM)  autodiff.lisp [RECURSION]
- - - - - - - - (%208-SC-LITERAL-TYPE E)  autodiff.lisp
- - - - - - - - - (%TRY-PARSE-TYPED-LITERAL EXPR LOCATION)  analysis/core.lisp [See above]
- - - - - - - - - (%208-SC-LITERAL-TYPE E)  autodiff.lisp [RECURSION]
- - - - - - - (%224-SC-TYPE-STRUCT TYPE)  autodiff.lisp
- - - - - - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - - - - - (%224-SC-MEMBERS INSTANCE-OR-HEAD)  autodiff.lisp [See above]
- - - - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - (%208-SC-INSTANCE TYPE TBIND)  autodiff.lisp [See above]
- - - - - (%224-SC-FOLD E)  autodiff.lisp
- - - - - - (%224-SC-FOLD E)  autodiff.lisp [RECURSION]
- - - - - (%224-SC-FAMILY INSTANCE)  autodiff.lisp [See above]
- - - - - (%224-SC-OPERATOR-FN-FOR E KINDS)  autodiff.lisp [See above]
- - - - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - - - (%224-SC-FN-SIGNATURE TD)  autodiff.lisp [See above]
- - - - - (%224-SC-TYPE-STRUCT TYPE)  autodiff.lisp [See above]
- - - - - (%208-SC-INSTANCE TYPE TBIND)  autodiff.lisp [See above]
- - - - - (%208-SC-BIND-TPARAMS TD ARGS ENV)  autodiff.lisp [See above]
- - - - (%224-SC-PROJ E M ENV)  autodiff.lisp [RECURSION]
- - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - (%224-SC-LET-ENV BINDINGS ENV)  autodiff.lisp [See above]
- - - - (%224-SC-MEMBERS INSTANCE-OR-HEAD)  autodiff.lisp [See above]
- - - - (%224-SC-FOLD E)  autodiff.lisp [See above]
- - - - (%224-SC-OPERATOR-FN-FOR E KINDS)  autodiff.lisp [See above]
- - - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - - (%224-SC-INLINE F ARGS ENV)  autodiff.lisp
- - - - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - (%224-SC-GIVE-UP WHY &REST ARGS)  autodiff.lisp [See above]
- - - - - (%208-SC-BIND-TPARAMS TD ARGS ENV)  autodiff.lisp [See above]
- - - - - (%223-TREE-MENTIONS-P SYM FORM)  autodiff.lisp [See above]
- - - (%224-SC-LET-ENV BINDINGS ENV)  autodiff.lisp [See above]
- - - (%224-SC-FOLD E)  autodiff.lisp [See above]
- - - (%224-SC-PROJ E M ENV)  autodiff.lisp [RECURSION]
- - - (%224-SC-KIND E ENV)  autodiff.lisp [See above]
- - - (%224-SC-OPERATOR-FN-FOR E KINDS)  autodiff.lisp [See above]
- - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - (%224-SC-INLINE F ARGS ENV)  autodiff.lisp [See above]
- - (%224-SC-SCAL FORM ENV)  autodiff.lisp [See above]
- - (%208-SC-MULTI-BINDING-P B)  autodiff.lisp [See above]
- - (%224-SC-KIND E ENV)  autodiff.lisp [See above]
- - (%208-SC-PROJ-NTH E K M ENV)  autodiff.lisp
- - - (%224-SC-NAME= SYM NAME)  autodiff.lisp [See above]
- - - (%224-SC-GIVE-UP WHY &REST ARGS)  autodiff.lisp [See above]
- - - (%224-SC-PROJ E M ENV)  autodiff.lisp [See above]
- - - (%224-SC-SCAL FORM ENV)  autodiff.lisp [See above]
- - - (%224-SC-LET-ENV BINDINGS ENV)  autodiff.lisp [See above]
- - - (%224-SC-KIND E ENV)  autodiff.lisp [See above]
- - - (%224-SC-OPERATOR-FN-FOR E KINDS)  autodiff.lisp [See above]
- - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - (%208-SC-PROJ-NTH E K M ENV)  autodiff.lisp [RECURSION]
- - - (%224-SC-INLINE F ARGS ENV)  autodiff.lisp [See above]

- (%224-STRUCT-FAMILY TYPE)  analysis/ops.lisp
- - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]

- (%225-FFT-VJP FORM CTX)  autodiff.lisp

- (%225-SCAN-FFT-EXCHANGE OP ARGS)  analysis/ops.lisp
- - (%225-SCAN-16BIT-ELEMENT-P ELEM)  analysis/ops.lisp
- - - (%225-16BIT-REAL-P TYPE)  analysis/ops.lisp
- - (%225-FFT-EXCHANGE-NAME TILE)  analysis/ops.lisp
- - (SCAN-FORM (FORM CONS))  analysis/core.lisp [See above]
- - (%225-FFT-EXCHANGE-LET XCH N BODY)  analysis/ops.lisp

- (%227-LAST-WORKGROUP-BODY BINDINGS BODY)  macros.lisp

- (%227-LINEAR-GROUP-ID-FORM)  macros.lisp

- (%227-LOCAL-COORDINATES-TEST IDS)  macros.lisp

- (%227-UNQUOTE-SET-TO DECL)  analysis/core.lisp

- (%228-ANALYZE-OFFSETS-FROM-FLAGS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-OFFSETS-FROM-FLAGS-FORM EXPR)  analysis/ops.lisp
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp
- - (%228-OFFSETS-FROM-FLAGS-CHECK-TYPES NORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (%228-FLAGS-CHECK-FLAGS-AND-COUNT WHO FLAGS COUNT ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - (%228-FLAGS-CHECK-VECTOR WHO V WHAT ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp
- - - - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [RECURSION]
- - - - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%CRISP-CELL-PARAM-TYPE-P PD-TYPE)  autodiff.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (%228-FLAGS-CHECK-VECTOR WHO V WHAT ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%228-FLAGS-EXPAND KIND FN VALS FLAGS IDENTITY OUT COUNT)  analysis/ops.lisp
- - - (%228-SEG-COMBINE FN LC LV RC RV)  analysis/ops.lisp
- - - (ORDERED-WORKGROUP-ID)  macros.lisp
- - - (COMPILER-NO-OP)  macros.lisp

- (%228-ANALYZE-REDUCE-SEGMENTS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-REDUCE-SEGMENTS-FORM EXPR)  analysis/ops.lisp
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - - (%228-SCAN-VEC-BOOL V KEY)  analysis/ops.lisp
- - - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (%228-REDUCE-SEGMENTS-CHECK-TYPES NORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (%228-REDUCE-SEGMENTS-EXPAND NORM)  analysis/ops.lisp
- - - (COMPILER-NO-OP)  macros.lisp [See above]

- (%228-ANALYZE-REDUCE-SEGMENTS-BY-FLAGS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-REDUCE-SEGMENTS-BY-FLAGS-FORM EXPR)  analysis/ops.lisp
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - - (%228-SCAN-VEC-BOOL V KEY)  analysis/ops.lisp [See above]
- - (%228-REDUCE-SEGMENTS-BY-FLAGS-CHECK-TYPES NORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (%228-FLAGS-CHECK-FLAGS-AND-COUNT WHO FLAGS COUNT ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%228-FLAGS-CHECK-VECTOR WHO V WHAT ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%228-REDUCE-SEGMENTS-BY-FLAGS-EXPAND NORM)  analysis/ops.lisp
- - - (%228-FLAGS-EXPAND KIND FN VALS FLAGS IDENTITY OUT COUNT)  analysis/ops.lisp [See above]

- (%228-ANALYZE-SCAN-VEC EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-SCAN-VEC-FORM EXPR)  analysis/ops.lisp
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (%228-SCAN-VEC-CHECK-TYPES NORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%228-SCAN-VEC-EXPAND NORM)  analysis/ops.lisp
- - - (%175-APPLY-BINOP FN A B)  analysis/ops.lisp
- - - (ORDERED-WORKGROUP-ID)  macros.lisp [See above]
- - - (COMPILER-NO-OP)  macros.lisp [See above]

- (%228-ANALYZE-SCAN-WARP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-SCAN-FORM EXPR)  analysis/ops.lisp
- - - (%228-SCAN-KEYS OP)  analysis/ops.lisp
- - - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%228-SCAN-WARP-EXPAND EXPR)  analysis/ops.lisp
- - - (COMPILER-NO-OP)  macros.lisp [See above]
- - (%228-MARK-TOTAL-UNIFORMITY NORM ENV LEVEL)  analysis/ops.lisp
- - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]

- (%228-ANALYZE-SCAN-WORKGROUP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%228-NORMALIZE-SCAN-FORM EXPR)  analysis/ops.lisp [See above]
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp
- - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%FUSED-REDUCE-WORKGROUP-FORM EXPR &OPTIONAL ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - (%INDEPENDENT-REDUCTION-EXPAND FORM)  analysis/ops.lisp
- - - - - (%FUNCTION-FORM-P X)  analysis/ops.lisp [See above]
- - - - (%CLAUSE-KEY CLAUSE MIN-LEN KEY)  analysis/ops.lisp
- - - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp
- - - - - (%TRY-PARSE-TYPED-LITERAL EXPR LOCATION)  analysis/core.lisp [See above]
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (%SCAN-TYPE-BY-NAME NAME)  analysis/ops.lisp
- - - - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [RECURSION]
- - - - (%CHECK-IDENTITY-MATCHES-VARIABLE OP-NAME VAR IDENTITY ELEM-TYPE ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-BINDING-NAME VAR KEY)  analysis/ops.lisp
- - - - (%IMPLICIT-SCRATCH-ALLOC-FORM KEY ELEM-TYPE)  analysis/ops.lisp
- - - - (WHEN-THREAD-IN-WARP-IS LANE &BODY BODY)  macros.lisp
- - - - - (%227-WARP-LANE-ID LANE)  macros.lisp
- - - - - - (%227-FAIL CONTROL &REST ARGS)  macros.lisp
- - - - (COMPILER-NO-OP)  macros.lisp [See above]
- - - (%FUSED-REDUCE-WORKGROUP-DEPENDENT-FORM EXPR &OPTIONAL ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - (%DEPENDENT-REDUCTION-VALIDATE FORM)  analysis/ops.lisp
- - - - (%CLAUSE-KEY CLAUSE MIN-LEN KEY)  analysis/ops.lisp [See above]
- - - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [See above]
- - - - (%CHECK-IDENTITY-MATCHES-VARIABLE OP-NAME VAR IDENTITY ELEM-TYPE ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-BINDING-NAME VAR KEY)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-ALLOC-FORM KEY ELEM-TYPE)  analysis/ops.lisp [See above]
- - - - (WHEN-THREAD-IN-WARP-IS LANE &BODY BODY)  macros.lisp [See above]
- - - - (COMPILER-NO-OP)  macros.lisp [See above]
- - - (%IMPLICIT-SCRATCH-MISSING-KEYS EXPR)  analysis/ops.lisp
- - - - (%IMPLICIT-SCRATCH-SPEC OP)  analysis/ops.lisp
- - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [See above]
- - - (%CHECK-IDENTITY-MATCHES-VARIABLE OP-NAME VAR IDENTITY ELEM-TYPE ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - (%IMPLICIT-SCRATCH-FORM EXPR ELEM-TYPE)  analysis/ops.lisp
- - - - (%IMPLICIT-SCRATCH-SPEC OP)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-MISSING-KEYS EXPR)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-BINDING-NAME VAR KEY)  analysis/ops.lisp [See above]
- - (%228-MARK-TOTAL-UNIFORMITY NORM ENV LEVEL)  analysis/ops.lisp [See above]

- (%228-CEIL-DIV-FORM A B)  analysis/ops.lisp

- (%228-FLAGS-HEAD-FORM FLAGS J)  analysis/ops.lisp

- (%228-FLAGS-LOOK-BACK FN IDENTITY VALUEP)  analysis/ops.lisp
- - (%228-SEG-COMBINE FN LC LV RC RV)  analysis/ops.lisp [See above]

- (%228-FLAGS-ROUND-SCAN FN IDENTITY VALUEP EXCLUSIVEP)  analysis/ops.lisp
- - (%228-SEG-COMBINE FN LC LV RC RV)  analysis/ops.lisp [See above]

- (%228-FLAGS-WARP-AND-WORKGROUP-SCAN FN IDENTITY VALUEP)  analysis/ops.lisp
- - (%228-SEG-COMBINE FN LC LV RC RV)  analysis/ops.lisp [See above]
- - (WHEN-THREAD-IN-WARP-IS LANE &BODY BODY)  macros.lisp [See above]

- (%228-FLAT-SEARCH-FORM OFFSETS LO HI D RESULT)  analysis/ops.lisp

- (%228-INT-LITERAL N SUFFIX)  analysis/ops.lisp

- (%228-LOOK-BACK-WORKGROUP-FORM FN TOTAL IDENTITY TILE LID)  analysis/ops.lisp

- (%228-SCAN-WORKGROUP-EXPAND EXPR)  analysis/ops.lisp
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]
- - (WHEN-THREAD-IN-WARP-IS LANE &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%228-SEGMENT-BOUNDS-BINDINGS OFFSETS S WARP-BROADCAST-P)  analysis/ops.lisp

- (%228-SEGMENT-ROUND-FORM FN VALS IDENTITY BASE-FORM END ACC)  analysis/ops.lisp

- (%228-SEGMENTS-BROADCAST-FORM SRC OFFSETS DST)  analysis/ops.lisp

- (%228-SEGMENTS-FLAT-FORM FN VALS OFFSETS IDENTITY OUT)  analysis/ops.lisp
- - (%228-SEG-COMBINE FN LC LV RC RV)  analysis/ops.lisp [See above]
- - (ORDERED-WORKGROUP-ID)  macros.lisp [See above]

- (%228-SEGMENTS-THREAD-FORM FN VALS OFFSETS IDENTITY OUT)  analysis/ops.lisp

- (%228-SEGMENTS-WARP-FORM FN VALS OFFSETS IDENTITY OUT)  analysis/ops.lisp

- (%228-SEGMENTS-WORKGROUP-FORM FN VALS OFFSETS IDENTITY OUT)  analysis/ops.lisp

- (%228-VJP-OFFSETS-FROM-FLAGS FORM CTX)  autodiff.lisp

- (%228-VJP-REDUCE-SEGMENTS FORM CTX)  autodiff.lisp
- - (%228-NORMALIZE-REDUCE-SEGMENTS-FORM EXPR)  analysis/ops.lisp [See above]
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]

- (%228-VJP-REDUCE-SEGMENTS-BY-FLAGS FORM CTX)  autodiff.lisp
- - (%228-NORMALIZE-REDUCE-SEGMENTS-BY-FLAGS-FORM EXPR)  analysis/ops.lisp [See above]
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]

- (%228-VJP-SCAN FORM CTX)  autodiff.lisp
- - (%228-NORMALIZE-SCAN-FORM EXPR)  analysis/ops.lisp [See above]
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]

- (%228-VJP-SCAN-VEC FORM CTX)  autodiff.lisp
- - (%228-NORMALIZE-SCAN-VEC-FORM EXPR)  analysis/ops.lisp [See above]
- - (%228-FAIL CONTROL &REST ARGS)  analysis/ops.lisp [See above]

- (%230-MACROEXPAND-HOOK EXPANDER FORM ENV)  reader.lisp
- - (%230-PARAMETER-OF SYM)  reader.lisp
- - (%230-PARAM-OF-TOKEN SYM)  reader.lisp
- - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]

- (%230-PAREN-READER STREAM CHAR)  reader.lisp
- - (%230-CRISP-READING-P)  reader.lisp
- - (%193-PAREN-READER STREAM CHAR)  reader.lisp
- - - (%193-LINE-OF OFFSET NEWLINES)  reader.lisp
- - (%230-DEF-PARAMETER-FORM-P FORM)  reader.lisp
- - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]
- - (%230-REGISTER FORM)  reader.lisp
- - - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]
- - - (%230-C-IDENTIFIER-P NAME)  reader.lisp
- - - (%230-LITERAL OBJ)  reader.lisp
- - - - (%TRY-PARSE-TYPED-LITERAL EXPR LOCATION)  analysis/core.lisp [See above]
- - - (%230-PARSED-DEFINES)  reader.lisp [See above]
- - - (%230-D-TOKEN NAME TYPE VALUE-STRING FLAG)  reader.lisp
- - - - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]
- - - - (%230-LITERAL OBJ)  reader.lisp [See above]
- - - - (%230-A-TYPE TYPE)  reader.lisp
- - - - (%230-INTEGER-RANGE TYPE)  reader.lisp
- - - - (%230-SUFFIX TYPE)  reader.lisp
- - (%230-SUBSTITUTE-LIST LIST)  reader.lisp
- - - (%230-PARAMETER-OF SYM)  reader.lisp [See above]
- - (%230-CHECK-REBINDING FORM)  reader.lisp
- - - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]

- (%230-SHARP-MINUS STREAM SUB-CHAR ARG)  reader.lisp
- - (%230-CRISP-READING-P)  reader.lisp [See above]
- - (%230-READ-CONDITIONAL STREAM SIGN)  reader.lisp
- - - (%230-FEATURE-TRUE-P TEST SIGN)  reader.lisp
- - - - (%230-FAIL FMT &REST ARGS)  reader.lisp [See above]

- (%230-SHARP-PLUS STREAM SUB-CHAR ARG)  reader.lisp
- - (%230-CRISP-READING-P)  reader.lisp [See above]
- - (%230-READ-CONDITIONAL STREAM SIGN)  reader.lisp [See above]

- (%AD-ASSEMBLE-PRIMAL-REPLAY BINDINGS STMTS BODY)  macros.lisp
- - (%225-ASSEMBLE-PRIMAL-REPLAY-CORE BINDINGS STMTS BODY)  macros.lisp
- - - (%225-ASSEMBLE-PRIMAL-REPLAY-CORE BINDINGS STMTS BODY)  macros.lisp [RECURSION]

- (%AD-REPLAY-SCALAR-WRITE-TARGETS FORM)  autodiff.lisp
- - (%AD-REPLAY-OP-NAME-P FORM NAME)  autodiff.lisp

- (%ANALYZE-ATOMIC-BINOP! EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%ATOMIC-BINOP-EXPAND EXPR)  analysis/ops.lisp
- - - (%ATOMIC-BINOP-PARTS EXPR)  analysis/ops.lisp [See above]
- - - (R-T-ASSERT-0 TEST &REST ARGS)  macros.lisp
- - - - (WHEN-THREAD-IS IDS &BODY BODY)  macros.lisp
- - - - - (%227-ELECTION-IDS FORM-NAME IDS BODY)  macros.lisp
- - - - - - (%227-FAIL CONTROL &REST ARGS)  macros.lisp [See above]
- - - - - - (%227-NAMES-A-CALL-P X)  macros.lisp
- - - - (R-T-ASSERT TEST &REST ARGS)  macros.lisp

- (%ANALYZE-ATOMIC-CAS-OK!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-ATOMIC-CAS!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (%ANALYZE-ATOMIC-OP! EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%ATOMIC-OP-EXPAND EXPR)  analysis/ops.lisp
- - - (%ATOMIC-OP-PARTS EXPR)  analysis/ops.lisp
- - - (R-T-ASSERT-0 TEST &REST ARGS)  macros.lisp [See above]

- (%ANALYZE-CHECK-REDUCE-VEC-ELEMENT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (%ANALYZE-CHECK-REDUCTION-IDENTITY EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%CHECK-IDENTITY-MATCHES-VARIABLE OP-NAME VAR IDENTITY ELEM-TYPE ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]

- (%ANALYZE-DOTIMES-CORE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - (%UNIFORMITY-JOIN STATES)  analysis/core.lisp [See above]
- - (%194-CALL-IN-SCOPE UNIFORMITY REASON THUNK)  analysis/control.lisp
- - - (%194-LEVEL U)  analysis/core.lisp
- - - (%194-MEET A B)  analysis/core.lisp
- - - - (%194-LEVEL U)  analysis/core.lisp [See above]
- - (ANALYZE-BODY-EXPRESSIONS BODY-LIST ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (%ANALYZE-GRID-REDUCE-ATOMIC EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp [See above]

- (%ANALYZE-GRID-REDUCE-CAS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp [See above]

- (%ANALYZE-GRID-REDUCE-LAST-MAN EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp [See above]

- (%ANALYZE-GRID-REDUCE-SECOND-STAGE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp [See above]

- (%ANALYZE-LET-STAR-REJECTED EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (%ANALYZE-LOOP-VARIANT-CORE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%LOOP-VARIANT-USAGE HEAD-NAME ROLES)  analysis/control.lisp
- - - (%LOOP-VARIANT-ROLE-NAME ROLE)  analysis/control.lisp
- - (%ANALYZE-LOOP-VARIANT-OPERAND FORM ROLE HEAD-NAME ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (%LOOP-VARIANT-ROLE-NAME ROLE)  analysis/control.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - (%UNIFORMITY-JOIN STATES)  analysis/core.lisp [See above]
- - (%LOOP-VARIANT-ROLE-NAME ROLE)  analysis/control.lisp [See above]
- - (%194-CALL-IN-SCOPE UNIFORMITY REASON THUNK)  analysis/control.lisp [See above]
- - (ANALYZE-BODY-EXPRESSIONS BODY-LIST ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (%ANALYZE-MAX-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%MF-REFUSE-CODE-COMPARE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%MF-FORMAT-TYPE-P TYPE)  macros.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%175-MINMAX-EXPAND EXPR WHICH LOCATION)  analysis/ops.lisp
- - - (%NARY-FOLD-LEFT EXPR)  analysis/ops.lisp

- (%ANALYZE-MIN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%MF-REFUSE-CODE-COMPARE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%175-MINMAX-EXPAND EXPR WHICH LOCATION)  analysis/ops.lisp [See above]

- (%ANALYZE-REDUCE-WARP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%FUSED-REDUCE-WARP-FORM EXPR)  analysis/ops.lisp
- - - (%INDEPENDENT-REDUCTION-EXPAND FORM)  analysis/ops.lisp [See above]
- - - (%REDUCE-WARP-CHECK-ACTIVE-THREADS ACTIVE-THREADS)  analysis/ops.lisp
- - - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - (COMPILER-NO-OP)  macros.lisp [See above]
- - (%CHECK-DEPENDENT-COMBINER OP-NAME COMBINER CLAUSES ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (%FUNCTION-FORM-P X)  analysis/ops.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%CHECK-REDUCTION-VJP OP-NAME COMBINER CLAUSES ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - (%FUNCTION-FORM-P X)  analysis/ops.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%DEPENDENT-REDUCTION-VALIDATE FORM)  analysis/ops.lisp [See above]
- - (%FUSED-REDUCE-WARP-DEPENDENT-FORM EXPR)  analysis/ops.lisp
- - - (%DEPENDENT-REDUCTION-VALIDATE FORM)  analysis/ops.lisp [See above]
- - - (%REDUCE-WARP-CHECK-ACTIVE-THREADS ACTIVE-THREADS)  analysis/ops.lisp [See above]
- - - (COMPILER-NO-OP)  macros.lisp [See above]
- - (%REDUCE-WARP-EXPAND EXPR)  analysis/ops.lisp
- - - (%REDUCE-WARP-CHECK-ACTIVE-THREADS ACTIVE-THREADS)  analysis/ops.lisp [See above]
- - - (COMPILER-NO-OP)  macros.lisp [See above]
- - (%194-REDUCED-VARIABLES EXPR)  analysis/ops.lisp
- - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]

- (%ANALYZE-REDUCE-WORKGROUP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-REDUCTION-MAYBE-IMPLICIT EXPR ENV CONTEXT LOCATION EXPANDER)  analysis/ops.lisp [See above]

- (%ANALYZE-SHUFFLE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%SHUFFLE-RESOLVE-WIDTH WIDTH-NODE OP-NAME LOCATION)  analysis/ops.lisp
- - - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - - (%SHUFFLE-LITERAL-INTEGER NODE)  analysis/ops.lisp
- - (%SHUFFLE-LITERAL-INTEGER NODE)  analysis/ops.lisp [See above]
- - (%SHUFFLE-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp
- - - (%194-NOTE KIND NAME LOCATION &OPTIONAL NESTED)  analysis/control.lisp [See above]
- - - (%194-COLLECTIVE-REFUSAL NAME LOCATION)  analysis/control.lisp [See above]

- (%ANALYZE-TYPE-INFINITY EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%TYPE-EXTREME-SCALAR-INFO EXPR LOCATION)  analysis/ops.lisp
- - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (%ANALYZE-WARP-COLLECTIVE-CHECK EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%SHUFFLE-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp [See above]

- (%ANALYZE-WARP-SIZE EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - (%173-WARP-SIZE)  analysis/core.lisp [See above]

- (%BUG212-USER-NAME SYM)  autodiff.lisp

- (%COMBINER-CALL COMBINER ARGS)  analysis/ops.lisp
- - (%FUNCTION-FORM-P X)  analysis/ops.lisp [See above]

- (%CT-COMPLEX-P SPEC)  analysis/compile-time.lisp
- - (%CT-UNMANGLED-HEAD SPEC)  analysis/compile-time.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (%CT-ENUMERATION-P SPEC)  analysis/compile-time.lisp
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (%CT-ENUMERATION NAME)  analysis/compile-time.lisp [See above]

- (%CT-FLOATING-POINT-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - (%CT-CRISP-TYPE SPEC)  analysis/compile-time.lisp [See above]
- - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]

- (%CT-HARDWARE-VECTOR-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%CT-INTEGER-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%CT-NUMBER FORM)  analysis/compile-time.lisp
- - (CT-EVAL FORM)  analysis/compile-time.lisp [See above]
- - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]

- (%CT-ORDERABLE-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%CT-RECORD-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]
- - (%CT-STORAGE-HANDLE-P SPEC)  analysis/compile-time.lisp [See above]

- (%CT-RESOLVE-VALUE VALUE)  macros.lisp

- (%CT-SCALAR-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%CT-SIGNED-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%CT-STRUCT-P SPEC)  analysis/compile-time.lisp
- - (%CT-CATEGORY SPEC)  analysis/compile-time.lisp [See above]

- (%FIND-RECORD-DEF RECORDS-SECTION NAME)  metadata-val.lisp

- (%FRAG8-READ SRC ELEM CAST-P RR CC)  mma.lisp

- (%GENERATE-BACKWARD-KERNEL-AST NAME PARAMS SIGNATURE-TYPES RAW-BODY)  macros.lisp
- - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - (%224-INLINE-AOS-MEMBER-READS FORM AOS-PARAMS)  autodiff.lisp
- - - (%224-AOS-MEMBER-ACCESSOR-P ACC STRUCT)  autodiff.lisp
- - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - (%224-INLINE-AOS-MEMBER-READS FORM AOS-PARAMS)  autodiff.lisp [RECURSION]
- - (%224-SCALARIZE-STRUCT-VALUES BODY PARAMS TYPES)  autodiff.lisp
- - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - (%208-SC-BODY-FAMILIES BODY)  autodiff.lisp
- - - - (%224-STRUCT-TEMPLATE-P HEAD)  autodiff.lisp [See above]
- - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%224-SC-TEMPLATE-FN F)  autodiff.lisp [See above]
- - - - (%208-SC-FN-RETURN-TYPES TD)  autodiff.lisp [See above]
- - - - (%224-SC-TYPE-STRUCT TYPE)  autodiff.lisp [See above]
- - - (%224-SC-SCAL FORM ENV)  autodiff.lisp [See above]
- - (%SPLIT-KERNEL-INPUTS-OUTPUTS PARAMS SIGNATURE-TYPES)  macros.lisp
- - (%GENERATE-BACKWARD-KERNEL-AST-BASE NAME PARAMS SIGNATURE-TYPES RAW-BODY)  macros.lisp
- - - (%SPLIT-KERNEL-INPUTS-OUTPUTS PARAMS SIGNATURE-TYPES)  macros.lisp [See above]
- - - (%187-REFUSE-GRAD-NAME-COLLISIONS KERNEL-NAME PARAM-NAMES)  autodiff.lisp
- - - (%EXPAND-RECORD-KERNEL-INPUTS INPUTS INPUT-TYPES PKG)  autodiff.lisp
- - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%GET-RECORD-RUNTIME-FIELDS REC-TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%RECORD-FIELD-PARAM-SYM PARAM-SYM FIELD-NAME PKG)  autodiff.lisp
- - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%SHADOW-TYPE-NAME-FOR STRUCT-TYPE-NAME)  autodiff.lisp [See above]
- - - - (%BUILD-STRUCT-FIELD-ADJ-ALIST PARAM-SYM STRUCT-TYPE PKG)  autodiff.lisp
- - - - - (%GET-RECORD-RUNTIME-FIELDS REC-TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%BUILD-STRUCT-FIELD-ADJ-ALIST PARAM-SYM STRUCT-TYPE PKG)  autodiff.lisp [RECURSION]
- - - (%223-CANONICALIZE-SOA-MEMBER-VIEWS BODY PARAMS TYPES)  autodiff.lisp
- - - - (%224-REFUSE-WHOLE-STRUCT-ELEMENT-ACCESS BODY PARAMS TYPES)  autodiff.lisp
- - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - (%224-CELL-OF-STRUCT-P TYPE-SPEC)  autodiff.lisp
- - - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - (%224-STRUCT-INSTANCE-SYMBOL TYPE)  structs.lisp [See above]
- - - - (%224-CANONICALIZE-MEMBER-VIEWS-CORE BODY PARAMS TYPES)  autodiff.lisp
- - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - (%223-SOA-VIEW-CANDIDATES BODY SOA-PARAMS)  autodiff.lisp
- - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - - (%223-COUNT-CAR SYM FORM)  autodiff.lisp
- - - - - - (%223-COUNT-CAR SYM FORM)  autodiff.lisp [RECURSION]
- - - - - (%223-SET!-TARGET-P SYM FORM)  autodiff.lisp
- - - - - - (%223-SET!-TARGET-P SYM FORM)  autodiff.lisp [RECURSION]
- - - - - (%223-REWRITE-VIEW-ACCESSES FORM ALIAS-HT)  autodiff.lisp
- - - - - - (%223-REWRITE-VIEW-ACCESSES FORM ALIAS-HT)  autodiff.lisp [RECURSION]
- - - (%223-CANONICALIZE-SOA-GET-STRUCT BODY INPUTS INPUT-TYPES)  autodiff.lisp
- - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - (%223-GET-STRUCT-CANDIDATES BODY SOA-INPUTS)  autodiff.lisp
- - - - (%223-COUNT-CAR SYM FORM)  autodiff.lisp [See above]
- - - - (%223-SET!-TARGET-P SYM FORM)  autodiff.lisp [See above]
- - - - (%223-ONLY-MEMBER-READS-P S STRUCT BINDING BODY)  autodiff.lisp
- - - - - (%223-MEMBER-ACCESSOR-OF-P FORM S STRUCT)  autodiff.lisp
- - - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - (%223-REWRITE-GET-STRUCT FORM ALIAS-HT DROP-BINDINGS)  autodiff.lisp
- - - - - (%223-REWRITE-GET-STRUCT FORM ALIAS-HT DROP-BINDINGS)  autodiff.lisp [RECURSION]
- - - (%223-CANONICALIZE-SCRATCH-SOA-VECTORS BODY)  autodiff.lisp
- - - - (%223-SCRATCH-SOA-CTOR-PARTS FORM)  autodiff.lisp
- - - - - (%225-SCRATCH-STRUCT-NAME TYPE)  autodiff.lisp
- - - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - - - (%TEMPLATE-STRUCT-TYPE-SPEC-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - (%225-ENSURE-TEMPLATE-STRUCT-INSTANTIATED TYPE)  types/validation.lisp [See above]
- - - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - - - (%223-COUNT-CAR SYM FORM)  autodiff.lisp [See above]
- - - - (%223-SET!-TARGET-P SYM FORM)  autodiff.lisp [See above]
- - - - (%223-TREE-MENTIONS-P SYM FORM)  autodiff.lisp [See above]
- - - - (%223-SCRATCH-SOA-USES-OK-P TILE STRUCT BINDING BODY)  autodiff.lisp
- - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - - (%223-REWRITE-SCRATCH-SOA FORM TILES)  autodiff.lisp
- - - - - (%223-REWRITE-SCRATCH-SOA FORM TILES)  autodiff.lisp [RECURSION]
- - - - - (%SOA-FIND-MEMBER STRUCT-NAME MEMBER-NAME)  structs.lisp [See above]
- - - (%BKG-PREPARE-BODY RAW-BODY RECORD-SUBS-HT RECORD-TYPE-HT INPUTS INPUT-TYPES)  macros.lisp
- - - - (%SUBSTITUTE-RECORD-ACCESSORS FORM RECORD-SUBS-HT RECORD-TYPE-HT)  autodiff.lisp
- - - - - (%SUBSTITUTE-RECORD-ACCESSORS FORM RECORD-SUBS-HT RECORD-TYPE-HT)  autodiff.lisp [RECURSION]
- - - - - (%RECORD-ACCESSOR-SYSTEM-GENERATED-P ACCESSOR-SYM REC-TYPE)  autodiff.lisp
- - - - (%MAKE-KERNEL-PARAM-TYPE-RESOLVER PARAMS TYPES)  macros.lisp
- - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - (%EXPAND-STRIDE-MACROS-IN-FORM-BASE FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - (%EXPAND-TENSOR-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - - (%RESOLVE-TENSOR-FORM-CT TENSOR-FORM TYPE-RESOLVER-FN)  macros.lisp
- - - - - - - - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - - - - - - - (%GET-TENSOR-CT CANON)  analysis/structs.lisp [See above]
- - - - - - - - (%TS-LAYOUT-TAG-TO-CT TAG N LOCATION)  analysis/control.lisp
- - - - - - - (%EXPAND-TENSOR-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp
- - - - - - - - (%TS-BUILD-STRIDE-BINDINGS EXTENTS-SYMS CT)  analysis/control.lisp
- - - - - - - - (%TS-BUILD-DECODE-BINDINGS FLAT-SYM BINDING-SYMS STRIDE-SYMS CT)  analysis/control.lisp
- - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp
- - - - - - (%EXPAND-GRID-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%EXPAND-GRID-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - - - - (%TS-BUILD-STRIDE-BINDINGS EXTENTS-SYMS CT)  analysis/control.lisp [See above]
- - - - - - - - (%TS-BUILD-DECODE-BINDINGS FLAT-SYM BINDING-SYMS STRIDE-SYMS CT)  analysis/control.lisp [See above]
- - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - (%EXPAND-LOOP-VECTOR-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%EXPAND-LOOP-VECTOR-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - (%EXPAND-TILE-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp [See above]
- - - - - - - (%EXPAND-TILE-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp
- - - - - - - - (%TILE-STRIDE-PARSE EXPR)  analysis/control.lisp
- - - - - - - - - (%TS-MAYBE-INFER-TILE-SHAPE TENSOR-FORM TILE-SPEC TILE-SPEC-KIND)  analysis/control.lisp
- - - - - - - - - - (%TS-DERIVE-FROM-AGREES-P DERIVE TENSOR-FORM TILE-SPEC)  analysis/control.lisp
- - - - - - - - - - - (%TS-NORMALIZE-DERIVE-FROM DERIVE)  analysis/control.lisp
- - - - - - - - (%TILE-VISIT-LOG-DECISION N TILE-SPEC-KIND TILE-SPEC STRIP-WIDTH)  analysis/control.lisp
- - - - - - - - (%TILE-VISIT-STRIP-WIDTH N TILE-SIZES)  compiler.lisp
- - - - - - - - - (%TILE-VISIT-OVERRIDE)  compiler.lisp
- - - - - - - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - - - - - - (%TS-PERSISTENT-GRID-P)  analysis/control.lisp
- - - - - - - - (%TILE-VISIT-OVERRIDE)  compiler.lisp [See above]
- - - - - - - - (%EXPAND-TILE-STRIDE-SWIZZLED TENSOR-FORM BINDINGS BODY-FORMS TS-SYMS TILE-SIZE-EXPR-FN STRIP-WIDTH LOCATION)  analysis/control.lisp
- - - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - - - (%EXPAND-WORKGROUP-STRIDED-OUTER-LOOP-WITH-TS-SYMS TENSOR-FORM N BINDINGS BODY-FORMS TS-SYMS TILE-SIZE-EXPR-FN LOCATION)  analysis/control.lisp
- - - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - (%EXPAND-HARDWARE-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp [See above]
- - - - - - - (%EXPAND-HARDWARE-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp
- - - - - - - - (%HARDWARE-STRIDE-PARSE EXPR)  analysis/control.lisp
- - - - - - - - (%EXPAND-HW-WORKGROUP-IDX-FORM TENSOR-FORM BINDINGS BODY-FORMS LOCATION)  analysis/control.lisp
- - - - - - - - - (%EXPAND-WORKGROUP-STRIDED-OUTER-LOOP-WITH-TS-SYMS TENSOR-FORM N BINDINGS BODY-FORMS TS-SYMS TILE-SIZE-EXPR-FN LOCATION)  analysis/control.lisp [See above]
- - - - - - - - (%EXPAND-HW-WARP-IDX-FORM TENSOR-FORM BINDINGS BODY-FORMS LOCATION)  analysis/control.lisp
- - - - - - - - - (%DETECT-BARE-LOAD-STORE-TILE-IN-FORM FORM PATH)  analysis/control.lisp
- - - - - - - - - - (%DETECT-BARE-LOAD-STORE-TILE-IN-FORM FORM PATH)  analysis/control.lisp [RECURSION]
- - - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - (%EXPAND-WORKGROUP-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - - - (%EXPAND-WORKGROUP-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - - - - (%WORKGROUP-STRIDE-PARSE EXPR)  analysis/control.lisp
- - - - - - - - (%BUILD-EXACT-ITER-COUNT-FORM START-SYM STRIDE-SYM LEN-SYM CL-PKG)  analysis/control.lisp [See above]
- - - - - - (%REDUCE-VEC-EXPAND FORM)  analysis/ops.lisp
- - - - - - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - - - - - - (%REDUCE-VEC-PARTIAL-NAME VEC OUT PKG)  analysis/ops.lisp
- - - - - - (%EXPAND-LET-STRIDE-OP FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp
- - - - - - - (%EXPAND-STRIDE-MACROS-IN-FORM FORM TYPE-RESOLVER-FN LOCATION)  macros.lisp [RECURSION]
- - - - - (%EXPAND-FAKE-QUANT-FORMS FORM)  macros.lisp
- - - - - - (%EXPAND-FAKE-QUANT-FORMS FORM)  macros.lisp [RECURSION]
- - - (%223-CANONICALIZE-LOOP-SOA-STRIDE BODY PARAMS TYPES)  autodiff.lisp
- - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - - - (%SOA-ACCESSOR-SYMBOL MEMBER-NAME)  analysis/structs.lisp [See above]
- - - - (%223-LOOP-SOA-STRIDE-FORM-P FORM)  autodiff.lisp
- - - (%COMPUTE-BACKWARD-KERNEL-PARAMS FLAT-INPUTS FLAT-INPUT-TYPES OUTPUTS OUTPUT-TYPES RECORD-SUBS-HT REC-GRAD-OUT-PARAMS REC-GRAD-OUT-TYPES PKG INPUTS)  macros.lisp
- - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%PROMOTE-TO-FLOAT-ADJOINT TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%INTEGER-TENSOR-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-NARROW-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp
- - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - (%CRISP-NARROW-FLOAT-SCALAR-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%NARROW-FLOAT-TENSOR-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp
- - - - - (%CRISP-NARROW-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - (%GET-TENSOR-CT CANON)  analysis/structs.lisp [See above]
- - - - (%ENSURE-TENSOR-READ-WRITE TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-INTEGER-CELL-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%INTEGER-CELL-ELEM-TO-FLOAT TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%CRISP-NARROW-FLOAT-SCALAR-P TYPE-SPEC)  autodiff.lisp [See above]
- - - (%BKG-REFUSE-IF-NOTHING-DIFFERENTIABLE NAME FLAT-INPUTS FLAT-INPUT-TYPES DIFF-FLAT-INPUTS STRUCT-SHADOW-INFO)  macros.lisp
- - - - (%HAS-DIFF-CAPABLE-SCALAR-INPUT-P FLAT-INPUT-TYPES)  macros.lisp
- - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (BRAND &REST ARGS)  macros.lisp [See above]
- - - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - (%EXPLODE-KERNEL-ARGS PARAMS SIGNATURE)  macros.lisp
- - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - (MARSHALL-CELL TYPE-ALIAS BYTE-SIZE PTR OFFSET)  macros.lisp
- - - - - (%REFUSE-INCOMPLETE-MARSHALL-TARGET MACRO-NAME TYPE-ALIAS)  macros.lisp
- - - - - - (%STORAGE-HANDLE-INCOMPLETE-ELEMENT TYPE-SPEC)  macros.lisp
- - - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - - - (INCOMPLETE-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - (%ENSURE-STORAGE-STRUCT-INSTANTIATED BASE PARAMS)  macros.lisp [See above]
- - - - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp [See above]
- - - (%BKG-KERNEL-FORM BWD-NAME BWD-PARAMS BWD-TYPES EXPLODED-PARAMS EXPLODED-TYPES BODY-FORMS)  macros.lisp
- - - - (DEF-KERNEL-EXACT NAME PARAMS &REST BODY)  macros.lisp
- - - - - (STRICT-VALID-TYPE-P SPEC)  macros.lisp
- - - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]
- - - (%BUG212-VERSION-SCALAR-WRITES BODY)  autodiff.lisp
- - - - (%BUG212-SEQ STMTS TOP OWNED ENV)  autodiff.lisp
- - - - - (%BUG212-INTERIOR FORM TOP ENV)  autodiff.lisp
- - - - - - (%BUG212-HEAD FORM)  autodiff.lisp
- - - - - - (%BUG212-SEQ STMTS TOP OWNED ENV)  autodiff.lisp [RECURSION]
- - - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp
- - - - - (%BUG212-NAME= SYM NAME)  autodiff.lisp
- - - - - (%BUG212-CAR-SAFE X)  autodiff.lisp
- - - - - (%BUG212-VERSIONABLE-P VAR ENV)  autodiff.lisp
- - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - (%BUG212-MENTIONS-P FORM SYM)  autodiff.lisp
- - - - - - (%BUG212-MENTIONS-P FORM SYM)  autodiff.lisp [RECURSION]
- - - - - (%BUG212-COMPOUND-P FORM)  autodiff.lisp
- - - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - - - (%BUG212-CONDITIONAL-HEAD-P FORM)  autodiff.lisp
- - - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - (%BUG212-BOUND-WITHIN FORM)  autodiff.lisp
- - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - - (%BUG212-SET-TARGETS FORM)  autodiff.lisp
- - - - - - (%BUG212-NAME= SYM NAME)  autodiff.lisp [See above]
- - - - - (%BUG212-FRESH-VERSION VAR)  autodiff.lisp
- - - - - (%BUG212-SEQ STMTS TOP OWNED ENV)  autodiff.lisp [RECURSION]
- - - - - (%BUG212-SUBST FORM ALIST)  autodiff.lisp
- - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - - (%BUG212-SUBST FORM ALIST)  autodiff.lisp [RECURSION]
- - - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - (%AD-CANONICALIZE-WARP-SPECIALIZATION FORM)  autodiff.lisp
- - - - (%LOWER-WARP-SPECIALIZATION EXPR LOCATION &KEY (GATED T))  analysis/control.lisp
- - - - - (%PARSE-WARP-SPECIALIZATION EXPR LOCATION)  analysis/control.lisp
- - - (%AD-VERSION-IN-PLACE-WRITES FLAT-ANF)  macros.lisp
- - - - (%AD-FORM-HEAD-NAME FORM)  macros.lisp
- - - - (%AD-VERSIONABLE-P V REST)  macros.lisp
- - - - - (%AD-TREE-HAS-HEAD-P SYM TREE)  macros.lisp
- - - - - - (%AD-TREE-HAS-HEAD-P SYM TREE)  macros.lisp [RECURSION]
- - - - - (%AD-MULTI-VALUE-BINDING-SHAPE-P FORM)  macros.lisp
- - - - - - (%AD-FORM-HEAD-NAME FORM)  macros.lisp [See above]
- - - - - (%AD-TREE-MENTIONS-P SYM TREE)  macros.lisp
- - - - - - (%AD-TREE-MENTIONS-P SYM TREE)  macros.lisp [RECURSION]
- - - - (%AD-VERSION-SYM V N)  macros.lisp
- - - - (%DEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp [See above]
- - - (FLATTEN-ANF-BODY ANF-BODY)  anf-transform.lisp [See above]
- - - (%MMA-AD-TILE-SOURCE-MAP FLAT-ANF)  autodiff.lisp
- - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp
- - - (%AD-REWRITE-PRIMAL-BINDINGS BINDINGS)  autodiff.lisp
- - - - (%AD-REWRITE-PRIMAL-TILE-READ EXPR)  autodiff.lisp
- - - - - (%AD-TILE-READ-P EXPR)  autodiff.lisp
- - - (%COLLECT-FORWARD-PRIMAL-BINDINGS FLAT-ANF ANF-BODY)  macros.lisp
- - - - (%COLLECT-MULTI-VALUE-ANF-BINDINGS ANF-BODY)  macros.lisp
- - - - (%VJP-FORM-MENTIONS-ANY-P FORM SYMS)  macros.lisp
- - - - - (%VJP-FORM-MENTIONS-ANY-P FORM SYMS)  macros.lisp [RECURSION]
- - - (%BKG-STRUCT-SHADOW-TABLE STRUCT-SHADOW-INFO FLAT-ANF)  macros.lisp
- - - - (%REGISTER-SHADOW-ANF-INTERMEDIATES FLAT-ANF SHADOW-HT)  autodiff.lisp
- - - - - (%NESTED-FIELD-INFO-P FIELD-INFO)  autodiff.lisp [See above]
- - - (%BKG-RECORD-PARAM-FIELD-ADJS-TABLE RECORD-SUBS-HT PKG)  macros.lisp
- - - (GENERATE-BACKWARD-WALK FLAT-ANF INPUTS OUTPUTS INPUT-TYPES OUTPUT-TYPES &KEY KERNEL-PKG)  autodiff.lisp
- - - - (%234-CHECK-SORTS-FOR-BACKWARD FLAT-ANF)  autodiff.lisp
- - - - - (%234-SORTED-ELEMENT-TYPE VEC FLAT-ANF)  autodiff.lisp
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%234-INTEGER-TYPE-P TY)  autodiff.lisp
- - - - (%210-FIND-STORE-TRANSFORM FORM)  autodiff.lisp
- - - - - (%210-SPLIT-TRANSFORMF KEYS)  mma.lisp [See above]
- - - - - (%210-FLOATING-TRANSFORM-P FN-FORM)  autodiff.lisp
- - - - - - (%MAP-ELEMENTS-FN-NAME FN-FORM)  mma.lisp [See above]
- - - - - (%210-FIND-STORE-TRANSFORM FORM)  autodiff.lisp [RECURSION]
- - - - (%210-SPLIT-TRANSFORMF KEYS)  mma.lisp [See above]
- - - - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - - - (%REFUSE-INTEGER-MMA-BACKWARD FORM)  autodiff.lisp
- - - - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - - - (%REFUSE-INTEGER-MMA-BACKWARD FORM)  autodiff.lisp [RECURSION]
- - - - (%AD-NORMALIZE-ANF-FOR-BACKWARD FLAT-ANF)  autodiff.lisp
- - - - - (%AD-INLINE-LITERAL-SHAPE-TEMPS FLAT-ANF)  autodiff.lisp
- - - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - - (%AD-CANONICALIZE-WGMMA FORM)  autodiff.lisp
- - - - - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - - - - (%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P DIMS)  autodiff.lisp
- - - - - - - (%HP-REGISTERS-PER-THREAD-DEFAULT &OPTIONAL (PROFILE
                                                           (ACTIVE-HARDWARE-PROFILE)))  hardware-profile.lisp [See above]
- - - - - (%AD-NORMALIZE-RING-VIEW-EXTENTS FORM RING-DIMS)  autodiff.lisp
- - - - - (%AD-REGISTER-RING-DIMS-MAP FLAT-ANF)  autodiff.lisp
- - - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - - (%AD-CANONICALIZE-REGISTER-RINGS FORM)  autodiff.lisp
- - - - - (%AD-NORMALIZE-REGISTER-EXTENTS FORM REG-DIMS)  autodiff.lisp
- - - - - (%AD-REGISTER-TILE-DIMS-MAP FLAT-ANF)  autodiff.lisp
- - - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - (%HW-SPLIT-SINCOS-BINDINGS FORM)  autodiff.lisp
- - - - - (%HW-OP-FORM-OP EXPR)  autodiff.lisp [See above]
- - - - (%AD-COLLECT-BARRIER-RING-SYMS FLAT-ANF)  autodiff.lisp
- - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - (%AD-COLLECT-VIEW-ALIASES FLAT-ANF)  autodiff.lisp
- - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - - (%AD-VIEW-CONSTRUCTOR-P FORM)  autodiff.lisp [See above]
- - - - (%GBW-RECORD-TEMP-ENTRIES FLAT-ANF KERNEL-PKG)  autodiff.lisp
- - - - - (%CRISP-RECORD-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%CRISP-STRUCT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%GET-RECORD-RUNTIME-FIELDS REC-TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%GBW-RECORD-FIELD-ADJS-TABLE RECORD-TEMP-ENTRIES)  autodiff.lisp
- - - - (%GBW-BASEPTR-SOURCES FLAT-ANF)  autodiff.lisp
- - - - (%GBW-FLOAT-TENSOR-INPUTS INPUTS INPUT-TYPES)  autodiff.lisp
- - - - - (%CRISP-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - (%GBW-SCRATCH-TILE-SYMS FLAT-ANF)  autodiff.lisp
- - - - (%MMA-AD-TILE-SOURCE-MAP FLAT-ANF)  autodiff.lisp [See above]
- - - - (%AD-ZERO DOUBLE-P)  autodiff.lisp
- - - - (%GFW-HOF-INLINE-BACKWARD FN ARGS V ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN SCRATCH-TILE-SYMS)  autodiff.lisp
- - - - - (%SUBST-FORM FORM SUBST-ALIST)  autodiff.lisp
- - - - - - (%SUBST-FORM FORM SUBST-ALIST)  autodiff.lisp [RECURSION]
- - - - - (%REMOVE-FUNCALL FORM FN-PARAM-SYM CONCRETE-FN-SYM)  autodiff.lisp
- - - - - - (%REMOVE-FUNCALL FORM FN-PARAM-SYM CONCRETE-FN-SYM)  autodiff.lisp [RECURSION]
- - - - - (FLATTEN-ANF-BODY ANF-BODY)  anf-transform.lisp [See above]
- - - - - (%EXTRACT-RETURN-VARS FLAT-ANF)  autodiff.lisp [See above]
- - - - - (%HANDLE-SINGLE-VALUE-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                      T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [See above]
- - - - - (%GFW-HOF-INLINE-BACKWARD FN ARGS V ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN SCRATCH-TILE-SYMS)  autodiff.lisp [RECURSION]
- - - - (%TRY-VJP FORM CTX)  autodiff.lisp
- - - - - (FIND-VJP HEAD)  autodiff.lisp
- - - - (%MMA-VIA-TILE-BACKWARD-LOGGED FORM DIMS-MAP SRC-MAP INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp
- - - - - (%MMA-VIA-TILE-BACKWARD FORM DIMS-MAP SRC-MAP INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG &OPTIONAL A-SRC-IN AOY-IN AOX-IN B-SRC-IN BOY-IN BOX-IN)  autodiff.lisp
- - - - - - (%AD-TILE-BASE OP)  autodiff.lisp
- - - - - - - (%AD-RESOLVE-VIEW-ALIAS SYM)  autodiff.lisp [See above]
- - - - - - - (%AD-TILE-BASE OP)  autodiff.lisp [RECURSION]
- - - - - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - - - - (%MMA-VJP-MMA-ADMISSIBLE-P MT NT KT)  autodiff.lisp
- - - - - - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - - - - - (%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P DIMS)  autodiff.lisp [See above]
- - - - - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]
- - - - - - (%AD-ADJ-ELEM FORWARD-ELEM CL-PKG)  autodiff.lisp
- - - - - - (%AD-ADJ-ZERO FORWARD-ELEM CL-PKG)  autodiff.lisp
- - - - (%MMA-AD-TILE-DIMS-MAP FLAT-ANF)  autodiff.lisp
- - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - (%GFW-TILE-AT-BACKWARD-FORM BWD-NAME FORM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp
- - - - - (%TLC-EXTRACT-TRANSPOSE-KEY KEY-ARGS)  autodiff.lisp
- - - - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]
- - - - (%MMA-AD-REGISTER-ACCUMULATOR-TILE-P SYM FLAT-ANF)  autodiff.lisp
- - - - - (%MMA-AD-REGISTER-TILE-BINDING-EXISTS-P SYM FLAT-ANF EXTRA-TEST)  autodiff.lisp
- - - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - - (%MMA-AD-REGISTER-OPERAND-TILE-P INIT-FORM)  autodiff.lisp
- - - - - (%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P DIMS)  autodiff.lisp [See above]
- - - - (%GFW-REGISTER-TILE-STORE-BACKWARD-FORM FORM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp
- - - - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]
- - - - (%GFW-PROCESS-SET! FORM EMIT-FN LOCAL-ADJ-FN INPUTS OUTPUTS SCRATCH-TILE-SYMS INTERMEDIATE-ZERO KERNEL-PKG)  autodiff.lisp
- - - - - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]
- - - - - (%223-SOA-MEMBER-PLACE-PARTS PLACE)  autodiff.lisp [See above]
- - - - - (%AD-LITERAL-SYMBOL-P SYM)  autodiff.lisp
- - - - (%AUGMENT-SCRATCH-ADJ-BINDINGS BINDINGS KERNEL-PKG)  autodiff.lisp
- - - - - (%MMA-AD-ADJ-INIT INIT-FORM)  autodiff.lisp
- - - - - - (%MMA-AD-REGISTER-OPERAND-TILE-P INIT-FORM)  autodiff.lisp [See above]
- - - - - - (%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P DIMS)  autodiff.lisp [See above]
- - - - - - (%AD-ADJ-ELEM FORWARD-ELEM CL-PKG)  autodiff.lisp [See above]
- - - - - - (%AD-ADJ-ZERO FORWARD-ELEM CL-PKG)  autodiff.lisp [See above]
- - - - - - (%PROMOTE-SCRATCH-INIT-FOR-AD INIT)  autodiff.lisp
- - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - (%CRISP-NARROW-FLOAT-SCALAR-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - (%PROMOTE-SCRATCH-INIT-FOR-AD-BASE INIT)  autodiff.lisp
- - - - - - - - (%SCRATCH-TENSOR-CANONICAL-SPEC OP ARGS)  analysis/structs.lisp [See above]
- - - - - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - (%INTEGER-SCALAR-TO-FLOAT-SCALAR TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - (%CRISP-NARROW-FLOAT-SCALAR-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - - - - (%EXTRACT-SCRATCH-SIZE-EXPR OP ARGS)  analysis/structs.lisp [See above]
- - - - (%GFW-PROCESS-LET FORM EMIT-FN PROCESS-FORM-FN BINDINGS AUGMENTED-BINDINGS BODY)  autodiff.lisp
- - - - - (%AD-REWRITE-PRIMAL-BINDINGS BINDINGS)  autodiff.lisp [See above]
- - - - - (%AD-BACKWARD-SLM-ZERO-FORMS BINDINGS)  autodiff.lisp
- - - - - - (%AD-ZERO DOUBLE-P)  autodiff.lisp [See above]
- - - - - (%AD-CHECK-UNRESOLVED-PRIMALS BINDINGS BODY)  autodiff.lisp
- - - - - - (%BUG213-USED-BINDING-NAMES BINDINGS BACKWARD)  autodiff.lisp
- - - - - - - (%VJP-FORM-MENTIONS-ANY-P FORM SYMS)  macros.lisp [See above]
- - - - - - (%AD-TILE-READ-P EXPR)  autodiff.lisp [See above]
- - - - - - (%VJP-FORM-MENTIONS-ANY-P FORM SYMS)  macros.lisp [See above]
- - - - - (%AD-REPLAY-FORMS-FOR-SCOPE FORMS &OPTIONAL INHERITED)  autodiff.lisp
- - - - - - (%AD-REPLAY-SLICE FORMS TILES)  autodiff.lisp
- - - - - - - (%AD-REPLAY-FILL-TARGETS FORM)  autodiff.lisp
- - - - - - - - (%AD-REPLAY-PLACE-SYM PLACE)  autodiff.lisp [See above]
- - - - - - - (%AD-REPLAY-BARRIER-P FORM)  autodiff.lisp
- - - - - - - - (%AD-REPLAY-OP-NAME-P FORM NAME)  autodiff.lisp [See above]
- - - - - - (%AD-REPLAY-CHECK-SAFE SLICE TILES)  autodiff.lisp
- - - - - (%BUG212-SCOPE-STATEMENT-REPLAY BINDINGS BODY)  autodiff.lisp
- - - - - - (%BUG212-REPLAY-FOR VARS FORMS)  autodiff.lisp
- - - - - - - (%BUG212-SET-TARGETS FORM)  autodiff.lisp [See above]
- - - - - - - (%BUG212-SLICE FORM)  autodiff.lisp
- - - - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - - - - (%BUG212-REPLAY-PURE-P VALUE)  autodiff.lisp
- - - - - - - - - (%AD-REPLAY-FILL-TARGETS FORM)  autodiff.lisp [See above]
- - - - - - - - - (%BUG212-SET-TARGETS FORM)  autodiff.lisp [See above]
- - - - - - - - - (%AD-REPLAY-BARRIER-P FORM)  autodiff.lisp [See above]
- - - - - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - - - - - (%BUG212-CAR-SAFE X)  autodiff.lisp [See above]
- - - - - - - - (%DOTIMES-BACKWARD-HEAD HEAD)  anf-transform.lisp
- - - - - - - - (%BUG212-SLICE FORM)  autodiff.lisp [RECURSION]
- - - - - - - (%BUG212-REPLAY-CHECK SLICE VARS)  autodiff.lisp
- - - - - - - - (%AD-REPLAY-READ-SYMS FORM)  autodiff.lisp
- - - - - - - - (%BUG212-HEAD FORM)  autodiff.lisp [See above]
- - - - - - - - (%AD-REWRITE-PRIMAL-BINDINGS BINDINGS)  autodiff.lisp [See above]
- - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - (%COLLECT-LOCALLY-BOUND-VARS BODY-FORMS)  autodiff.lisp
- - - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - (%GFW-PROCESS-DOTIMES FORM EMIT-FN PROCESS-FORM-FN BINDING BODY LOCAL-VARS ADJOINT-MAP INTERMEDIATE-ZERO)  autodiff.lisp
- - - - - (%RFL-FREE-IN-FORMS-P FORMS)  analysis/control.lisp [See above]
- - - - - (%RFL-HEAD-NAME FORM)  analysis/control.lisp [See above]
- - - - - (%AD-CHECK-LOOP-CARRIED-PRIMALS BINDING BODY LOCAL-VARS BACKWARD-FORMS)  autodiff.lisp
- - - - - - (%AD-LOOP-CARRIED-TAINTED BODY LOCAL-VARS)  autodiff.lisp
- - - - - - (%AD-STALE-PRIMAL-READS FORMS TAINTED)  autodiff.lisp
- - - - - (%AD-REPLAY-FORMS-FOR-SCOPE FORMS &OPTIONAL INHERITED)  autodiff.lisp [See above]
- - - - (%GFW-PROCESS-IF FORM EMIT-FN PROCESS-FORM-FN COND-FORM THEN-FORM ELSE-FORM)  autodiff.lisp
- - - - - (%BUG212-CHECK-CONDITIONAL-REPLAY THEN-FORM ELSE-FORM BACKWARD-FORMS)  autodiff.lisp
- - - - - - (%AD-LOOP-CARRIED-TAINTED BODY LOCAL-VARS)  autodiff.lisp [See above]
- - - - - - (%AD-STALE-PRIMAL-READS FORMS TAINTED)  autodiff.lisp [See above]
- - - - (%GFW-WHEN-UNLESS-AS-IF FORM)  autodiff.lisp
- - - - (%EMIT-FOREIGN-BACKWARD FN ARGS T-ADJ-FORMS PKG EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp [See above]
- - - - (%AD-SUB-FN-INLINABLE-P FN)  autodiff.lisp
- - - - (%GFW-PROCESS-VOID-SUB-FN-CALL FORM EMIT-FN PROCESS-FORM-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - (%AD-INLINE-SUB-FN-BACKWARD FN ARGS EMIT-FN PROCESS-FORM-FN)  autodiff.lisp
- - - - - - (%AD-SUB-FN-INLINABLE-P FN)  autodiff.lisp [See above]
- - - - - - (%SUBST-FORM FORM SUBST-ALIST)  autodiff.lisp [See above]
- - - - - - (FLATTEN-ANF-BODY ANF-BODY)  anf-transform.lisp [See above]
- - - - - (%EMIT-SUB-FN-BACKWARD FN ARGS BKWD-FN T-ADJ-FORMS N-FP PKG EMIT-FN LOCAL-ADJ-FN &OPTIONAL (SYM-PREFIX
                                                                                                      BW))  autodiff.lisp [See above]
- - - - (%HANDLE-SINGLE-VALUE-BACKWARD V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN (ERROR-ON-UNKNOWN
                                                                                                    T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)  autodiff.lisp [See above]
- - - - (%GFW-PROCESS-MULTI-VALUE-BINDING FORM EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - (%EMIT-FOREIGN-BACKWARD FN ARGS T-ADJ-FORMS PKG EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp [See above]
- - - - - (%EMIT-SUB-FN-BACKWARD FN ARGS BKWD-FN T-ADJ-FORMS N-FP PKG EMIT-FN LOCAL-ADJ-FN &OPTIONAL (SYM-PREFIX
                                                                                                      BW))  autodiff.lisp [See above]
- - - - (%GBW-EMIT-INPUT-GRAD-WRITES INPUTS INPUT-TYPES ANY-OUTPUT-DOUBLE KERNEL-PKG EMIT-FN LOCAL-ADJ-FN)  autodiff.lisp
- - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - - (%CRISP-FLOAT-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%CRISP-INTEGER-TENSOR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - - - - (%224-AOS-PARTS TYPE)  structs.lisp [See above]
- - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%AD-PROMOTES-TO-DOUBLE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%GBW-ASSEMBLE-BACKWARD ADJOINT-MAP BACKWARD-FORMS FLAT-ANF INPUTS INPUT-TYPES ANY-OUTPUT-DOUBLE KERNEL-PKG)  autodiff.lisp
- - - - - (%AD-ZERO DOUBLE-P)  autodiff.lisp [See above]
- - - - - (%AD-PROMOTES-TO-DOUBLE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%MMA-AD-ADJ-INIT INIT-FORM)  autodiff.lisp [See above]
- - - - - (%AD-ENSURE-RING-ADJ-BINDINGS BACKWARD FLAT-ANF KERNEL-PKG)  autodiff.lisp
- - - - - - (%AD-ZERO-BACKWARD-SLM BACKWARD)  autodiff.lisp
- - - - - - - (%AD-BACKWARD-SLM-ZERO-FORMS BINDINGS)  autodiff.lisp [See above]
- - - - - - (%AD-RING-CTOR-BINDINGS FLAT-ANF)  autodiff.lisp
- - - - - - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - - - - (%AD-FORM-MENTIONS-P FORM SYM)  autodiff.lisp
- - - - - - - (%AD-FORM-MENTIONS-P FORM SYM)  autodiff.lisp [RECURSION]
- - - - - (%225-PLAN-TOP-LEVEL-REPLAY FLAT-ANF BACKWARD)  autodiff.lisp
- - - - - - (%BUG213-USED-BINDING-NAMES BINDINGS BACKWARD)  autodiff.lisp [See above]
- - - - - - (%AD-TILE-READ-P EXPR)  autodiff.lisp [See above]
- - - - - - (%AD-REPLAY-SLICE FORMS TILES)  autodiff.lisp [See above]
- - - - - - (%AD-REPLAY-CHECK-SAFE SLICE TILES)  autodiff.lisp [See above]
- - - - - - (%BUG212-PLAN-TOP-LEVEL-STATEMENT-REPLAY FLAT-ANF)  autodiff.lisp
- - - - - - - (%BUG212-SET-TARGETS FORM)  autodiff.lisp [See above]
- - - - - - - (%BUG212-SLICE FORM)  autodiff.lisp [See above]
- - - - - - - (%BUG212-REPLAY-CHECK SLICE VARS)  autodiff.lisp [See above]
- - - - - (%AD-PRUNE-DEAD-SCRATCH FORM)  autodiff.lisp
- - - - - - (%AD-DEAD-SCRATCH-SYMS FORM)  autodiff.lisp
- - - - - (%AD-REPLAY-FINISH RESULT FLAT-ANF)  autodiff.lisp
- - - - - - (%AD-REPLAY-FORMS-FOR-SCOPE FORMS &OPTIONAL INHERITED)  autodiff.lisp [See above]
- - - (%BKG-FIX-UP-WALK RAW-BACKWARD-WALK GRAD-CELL-SYMS STRUCT-SHADOW-INFO)  macros.lisp
- - - - (%FIX-RECORD-GRAD-CELL-EMISSIONS FORM GRAD-CELL-SYMS)  autodiff.lisp
- - - - - (%FIX-RECORD-GRAD-CELL-EMISSIONS FORM GRAD-CELL-SYMS)  autodiff.lisp [RECURSION]
- - - - (%COLLECT-ALL-LEAF-ADJ-SYMS FIELD-ADJ-ALIST)  autodiff.lisp
- - - - - (%NESTED-FIELD-INFO-P FIELD-INFO)  autodiff.lisp [See above]
- - - - - (%COLLECT-ALL-LEAF-ADJ-SYMS FIELD-ADJ-ALIST)  autodiff.lisp [RECURSION]
- - - - (%ENSURE-LEAF-ADJ-BINDINGS FORM LEAF-ADJ-SYMS)  autodiff.lisp
- - - - (%FIX-STRUCT-SHADOW-WRITES FORM STRUCT-SHADOW-INFO)  autodiff.lisp

- (%GENERATE-RAW-ACCESSOR MEMBER-SPEC NAME PKG RUNTIME-INDEX)  macros.lisp
- - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]

- (%GENERATE-STRUCT-ACCESSOR MEMBER-SPEC NAME PKG RUNTIME-INDEX)  macros.lisp
- - (%PARSE-CT-LITERAL VALUE)  macros.lisp [See above]
- - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]

- (%GRID-REDUCE-ATOMIC-EXPAND EXPR)  analysis/ops.lisp
- - (%GRID-REDUCE-ATOMIC-PARTS EXPR)  analysis/ops.lisp [See above]
- - (%GRID-ATOMIC-OP-NAME FN)  analysis/ops.lisp [See above]
- - (%NOTE-REDUCTION-LAUNCH-INIT OP RETURN-CELL IDENTITY)  analysis/ops.lisp
- - - (%REDUCTION-IDENTITY-VALUE FORM)  analysis/ops.lisp
- - - - (%TRY-PARSE-TYPED-LITERAL EXPR LOCATION)  analysis/core.lisp [See above]
- - - - (%REDUCTION-IDENTITY-VALUE FORM)  analysis/ops.lisp [RECURSION]
- - - - (%ANALYZE-TYPE-MIN EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - (%TYPE-EXTREME-SCALAR-INFO EXPR LOCATION)  analysis/ops.lisp [See above]
- - - - - (%FLOAT-TYPE-EXTREME TYPE-SYM BITS)  analysis/ops.lisp
- - - - (%ANALYZE-TYPE-MAX EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - - (%TYPE-EXTREME-SCALAR-INFO EXPR LOCATION)  analysis/ops.lisp [See above]
- - - - - (%FLOAT-TYPE-EXTREME TYPE-SYM BITS)  analysis/ops.lisp [See above]
- - - - (%TYPE-EXTREME-SCALAR-INFO EXPR LOCATION)  analysis/ops.lisp [See above]
- - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp
- - - (%227-ELECTION-IDS FORM-NAME IDS BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%GRID-REDUCE-CAS-EXPAND EXPR)  analysis/ops.lisp
- - (%GRID-REDUCE-CAS-PARTS EXPR)  analysis/ops.lisp [See above]
- - (%NOTE-REDUCTION-LAUNCH-INIT OP RETURN-CELL IDENTITY)  analysis/ops.lisp [See above]
- - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%GRID-REDUCE-LAST-MAN-EXPAND EXPR)  analysis/ops.lisp
- - (%GRID-REDUCE-LAST-MAN-PARTS EXPR)  analysis/ops.lisp [See above]
- - (R-T-ASSERT-0 TEST &REST ARGS)  macros.lisp [See above]
- - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%GRID-REDUCE-SECOND-STAGE-EXPAND EXPR)  analysis/ops.lisp
- - (%GRID-REDUCE-SECOND-STAGE-PARTS EXPR)  analysis/ops.lisp [See above]
- - (R-T-ASSERT-0 TEST &REST ARGS)  macros.lisp [See above]
- - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%HAS-EXPLICIT-N ARGS)  autodiff.lisp
- - (%IS-TENSOR-ALIAS SYM)  autodiff.lisp [See above]

- (%HP-MMA-SHAPE-ENTRY-P X)  hardware-profile.lisp
- - (%HP-3-POS-INTS-P X)  hardware-profile.lisp [See above]

- (%KEYWORD-LITERAL-TYPE->ENUM TYPE)  templates.lisp
- - (%ENUMERATIONS-CONTAINING-KEYWORD KW)  templates.lisp

- (%LAST-WORKGROUP-TICKET-FORM COUNTER FLAG TOTAL-GROUPS)  analysis/ops.lisp

- (%LLVM-CONST-INT-VALUE VAL)  codegen.lisp

- (%LLVM-INSTR-OPCODE VAL)  codegen.lisp

- (%METACRISP-FIND-KERNEL FORMS KERNEL-NAME)  metadata-val.lisp
- - (%METACRISP-SECTION FORMS KEY)  metadata-val.lisp

- (%MMA-AD-PRELOWER-MMTS FORM)  autodiff.lisp
- - (%MMTS-REGISTER-DIMS-MAP BINDINGS)  mma.lisp [See above]
- - (%MMA-AD-EXPAND-MMTS-IN-FORM FORM REG-MAP)  autodiff.lisp
- - - (%MMTS-HEAD-P FORM)  mma.lisp
- - - (%MMTS-PARSE EXPR LOCATION)  analysis/control.lisp
- - - (%MMTS-LET-ACCUMULATOR-ENTRY C-TILE BODY LOCATION)  analysis/control.lisp
- - - - (%MMTS-SPLIT-SECTIONS BODY &OPTIONAL LOCATION)  analysis/control.lisp [See above]
- - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - (%MMTS-LOWER C-FORM C-TILE TILE-SPEC K-FORM K-STEP GRID-Y GRID-X GRID-K BODY LOCATION &OPTIONAL (RESET-VALUE
                                                                                                       0.0))  analysis/control.lisp
- - - - (%MMTS-SPLIT-SECTIONS BODY &OPTIONAL LOCATION)  analysis/control.lisp [See above]
- - - - (%MMTS-ACCUMULATOR-MAP-TARGET REDUCTION-BODY C-TILE)  analysis/control.lisp
- - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - (%FORM-TREE-MENTIONS-STORE-TILE-P FORMS)  analysis/control.lisp
- - - - (%MMTS-RESET-FORMS C-TILE LET-BINDINGS TILE-SPEC RESET-VALUE FILL-SYM SYNC-SYM)  analysis/control.lisp
- - - - - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - - (%MMA-AD-EXPAND-MMTS-IN-FORM FORM REG-MAP)  autodiff.lisp [RECURSION]

- (%MMA-AD-REGISTER-TILE-P SYM FLAT-ANF)  autodiff.lisp
- - (%MMA-AD-REGISTER-TILE-BINDING-EXISTS-P SYM FLAT-ANF EXTRA-TEST)  autodiff.lisp [See above]

- (%MMA-AD-TRANSPOSED-STAGE DST SRC ORIGIN ROWS COLS)  autodiff.lisp

- (%MMA-AD-UNSCALE-TILE-ORIGIN ORIGIN)  autodiff.lisp

- (%MULTICAST-1D-EXTENT DIMS)  analysis/control.lisp

- (%PTX-ENTRY-DEMOTE-TYPE TY)  codegen.lisp
- - (LLVM-TYPE-KIND-IS-POINTER? TY) :CRISP.LLVM-BINDINGS  llvm-bindings.lisp [See above]
- - (%PTX-ENTRY-ILLEGAL-ADDRSPACE-P AS)  codegen.lisp [See above]

- (%RECORD-MEMBER-COUNT REC-FORM)  metadata-val.lisp

- (%REDUCE-WORKGROUP-EXPAND EXPR)  analysis/ops.lisp
- - (WHEN-THREAD-IN-WARP-IS LANE &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (%REDUCTION-VJP-ADJOINT-TYPE TY)  analysis/ops.lisp
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (%ROLE-NAME-EQ A B)  analysis/control.lisp

- (%SCAN-REDUCTION-MAYBE-IMPLICIT OP ARGS NEXT)  analysis/ops.lisp
- - (%INDEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp
- - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - (SCAN-FORM (FORM CONS))  analysis/core.lisp [See above]
- - (%FUSED-REDUCE-WORKGROUP-FORM EXPR &OPTIONAL ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - (%DEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp [See above]
- - (%FUSED-REDUCE-WORKGROUP-DEPENDENT-FORM EXPR &OPTIONAL ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - (%IMPLICIT-SCRATCH-MISSING-KEYS EXPR)  analysis/ops.lisp [See above]
- - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [See above]
- - (%IMPLICIT-SCRATCH-FORM EXPR ELEM-TYPE)  analysis/ops.lisp [See above]

- (%SPV-COOP-USES-P TXT TYPE-ID)  mma.lisp
- - (%SPV-TOKENS S)  mma.lisp

- (%SPV-FLOAT-IDS TXT WIDTH)  mma.lisp
- - (%SPV-TOKENS S)  mma.lisp [See above]

- (%UNSUPPORTED-FORM-HINT FORM)  errors.lisp

- (%VJP-LOAD-FRAGMENT FORM CTX)  autodiff.lisp
- - (%VJP-FRAGMENT-CONSUMED-BY-FUSED-STORE-P FRAG-SYM FLAT-ANF)  autodiff.lisp

- (%VJP-MMA-ACCUMULATE-VIA-TILE FORM CTX)  autodiff.lisp
- - (%MMA-AD-TILE-DIMS-MAP FLAT-ANF)  autodiff.lisp [See above]
- - (%MMA-AD-TILE-SOURCE-MAP FLAT-ANF)  autodiff.lisp [See above]
- - (%AD-RING-LOAD-SITES FLAT-ANF)  autodiff.lisp
- - - (%MMA-AD-WALK-FORMS TREE FN)  autodiff.lisp [See above]
- - - (%AD-TILE-BASE OP)  autodiff.lisp [See above]
- - (%AD-TILE-BASE OP)  autodiff.lisp [See above]
- - (%MMA-VJP-OPERAND-REF OP SRC-MAP DIMS-MAP INPUTS &OPTIONAL RING-SITES)  autodiff.lisp
- - - (%AD-RESOLVE-VIEW-ALIAS SYM)  autodiff.lisp [See above]
- - - (%AD-TILE-BASE OP)  autodiff.lisp [See above]
- - - (%AD-RECONCILE-RING-ORIGIN SITES K-VAR &OPTIONAL SLOT-IDX)  autodiff.lisp
- - - - (%AD-CANON-RING-SLOTS FORM MARKER)  autodiff.lisp
- - - - - (%AD-CANON-RING-SLOTS FORM MARKER)  autodiff.lisp [RECURSION]
- - - - (%AD-SUBST-RING-SLOT FORM MARKER IDX)  autodiff.lisp
- - - - - (%AD-SUBST-RING-SLOT FORM MARKER IDX)  autodiff.lisp [RECURSION]
- - - - (%AD-FORM-MERGE A B REPL)  autodiff.lisp
- - - - - (%AD-FORM-MERGE A B REPL)  autodiff.lisp [RECURSION]
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]
- - (%MMA-VJP-MMA-ADMISSIBLE-P MT NT KT)  autodiff.lisp [See above]
- - (%MMA-VIA-TILE-BACKWARD FORM DIMS-MAP SRC-MAP INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG &OPTIONAL A-SRC-IN AOY-IN AOX-IN B-SRC-IN BOY-IN BOX-IN)  autodiff.lisp [See above]
- - (%MMA-VJP-SCALAR-LOWERING MT NT KT C-ADJ A-OP B-OP A-ADJ B-ADJ A-SRC AOY AOX B-SRC BOY BOX PKG &OPTIONAL A-GRAD B-GRAD ACC-ELEM)  autodiff.lisp
- - - (%AD-ADJ-ELEM FORWARD-ELEM CL-PKG)  autodiff.lisp [See above]
- - - (%AD-ADJ-ZERO FORWARD-ELEM CL-PKG)  autodiff.lisp [See above]
- - - (%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P DIMS)  autodiff.lisp [See above]
- - (%VJP-VIA-TILE-BODY-MAP FORM)  autodiff.lisp
- - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - (%MAP-ELEMENTS-GRAD-NAME FN-FORM PKG)  mma.lisp
- - - (%MAP-ELEMENTS-FN-NAME FN-FORM)  mma.lisp [See above]

- (%VJP-STORE-FRAGMENT FORM CTX)  autodiff.lisp
- - (%VJP-FRAGMENT-SOURCE FRAG-SYM FLAT-ANF WHICH)  autodiff.lisp
- - - (%VJP-RESOLVE-ANF-VALUE SYM FLAT-ANF)  autodiff.lisp
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (%TLC-BWD-ADJ-NAME SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)  autodiff.lisp [See above]

- (%WGMMA-STRUCT-OF-FLOATS MODULE NACC)  mma.lisp

- (ANALYZE-%208-LOAD-SCALES EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - (%KERNEL-PARAM-CONTIGUOUS-TERM KERNEL SYM)  analysis/core.lisp [See above]
- - (%208-BLOCK-STEP INFO)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-%CP-ASYNC-COMMIT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-%CP-ASYNC-COMMIT-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-%CP-ASYNC-COPY-ELEM-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%ELEMENT-OF-CAST-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-ARRAY-ELEMENT-TYPE TYPE)  analysis/structs.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%IN-WARP-ROLE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-%LOAD-TILE-AT-BWD-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%EXPAND-LOAD-TILE-AT-BWD-FORM EXPR LOCATION)  analysis/control.lisp
- - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - (%TLC-TRANSPOSE-PERMUTATION N TRANSPOSE-FORM LOCATION)  analysis/control.lisp [See above]
- - - (%TLC-SOURCE-COORD-EXPRS N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)  analysis/control.lisp [See above]
- - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp [See above]
- - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp [See above]

- (ANALYZE-%MAKE-CT-ARRAY EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp [See above]

- (ANALYZE-%PAIR-OK-P-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%197-PAIR-ELEM-BYTES ELEM-TYPE)  analysis/control.lisp
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%RUN-OK-P-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%197-PAIR-ELEM-BYTES ELEM-TYPE)  analysis/control.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%SOA-LAYOUT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (%SOA-LAYOUT-FORM STRUCT-NAME PITCH-FORM &OPTIONAL MEMBER)  structs.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-%SOA-OVER-SCRATCH-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (%EXPAND-SOA-VECTOR-TYPE-SPECIFIER ELEMENT-TYPE REST-ARGS SPEC)  types/validation.lisp [See above]
- - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%225-RECORD-SCRATCH-TILE CONTEXT N ELEM LAYOUT AS)  analysis/structs.lisp

- (ANALYZE-%SPIRV-ASYNC-COPY-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%STORE-PAIR-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%197-PAIR-ELEM-BYTES ELEM-TYPE)  analysis/control.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%STORE-RUN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%197-PAIR-ELEM-BYTES ELEM-TYPE)  analysis/control.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-%STORE-TILE-AT-BWD-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%EXPAND-STORE-TILE-AT-BWD-FORM EXPR LOCATION)  analysis/control.lisp
- - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - (%TLC-TRANSPOSE-PERMUTATION N TRANSPOSE-FORM LOCATION)  analysis/control.lisp [See above]
- - - (%TLC-SOURCE-COORD-EXPRS N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)  analysis/control.lisp [See above]
- - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp [See above]
- - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp [See above]

- (ANALYZE-%TCGEN05-FENCE EXPR ENV CONTEXT LOCATION)  mma.lisp

- (ANALYZE-%TCGEN05-LD EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%208-ACC-INT-P ACC-TYPE)  mma.lisp
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%ENSURE-TCGEN05-ROW-TYPE-S32)  mma.lisp
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - (%ENSURE-TCGEN05-ROW-TYPE)  mma.lisp
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]

- (ANALYZE-%TCGEN05-MMA EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp
- - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%ELEM-COOP-TYPE ELEM)  mma.lisp
- - - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - (%208-KERNEL-KEY CONTEXT)  mma.lisp
- - (%208-KERNEL-INFO KEY)  mma.lisp
- - (%208-ISSUE-WARP)  mma.lisp

- (ANALYZE-%TCGEN05-MMA-BS EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%208-BLOCK-STEP INFO)  mma.lisp [See above]
- - (%208-ASSIGN-COLUMNS CONTEXT LOCATION NCOLS FORM-NAME)  mma.lisp
- - - (%208-KERNEL-KEY CONTEXT)  mma.lisp [See above]
- - - (%208-KERNEL-INFO KEY)  mma.lisp [See above]
- - (%208-KERNEL-KEY CONTEXT)  mma.lisp [See above]
- - (%208-KERNEL-INFO KEY)  mma.lisp [See above]
- - (%208-ISSUE-WARP)  mma.lisp [See above]

- (ANALYZE-%TCGEN05-RESET EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]

- (ANALYZE-%UNIFORM-WHEN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-%UNIFORM-IF-IMPL EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (TRY-CONSTANT-FOLD NODE)  analysis/ops.lisp
- - - - (TRY-CONSTANT-FOLD NODE)  analysis/ops.lisp [RECURSION]
- - - (ENSURE-BRANCH-COMPATIBILITY THEN-NODE ELSE-NODE LOCATION)  analysis/control.lisp
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%ENUM-TYPE-FOR-BRANCH TYPE)  analysis/control.lisp
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%ENUMERATIONS-CONTAINING-KEYWORD KW)  templates.lisp [See above]
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (GET-PROMOTED-TYPE TYPE-A-NAME TYPE-B-NAME)  type-checker.lisp
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - - - (RESOLVE-DOMINANCE TYPE-A TYPE-B)  types/hierarchy.lisp
- - - - - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp [See above]
- - - - - - (FIND-COMMON-PROMOTED-TYPE TYPE-A TYPE-B)  types/hierarchy.lisp
- - - - - - - (GET-REACHABLE-TYPES TYPE-NAME)  types/hierarchy.lisp
- - - - (CREATE-IMPLICIT-CAST NODE TARGET-TYPE LOCATION)  analysis/ops.lisp

- (ANALYZE-%VOLATILE-READ-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-185-BIT-OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]
- - (%185-COERCE-LITERAL-NODE FORM NODE TO-TYPE ENV CONTEXT LOCATION POS)  analysis/ops.lisp
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-185-MATH-OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%185-CRISP-SYM NAME)  analysis/ops.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - (%185-COERCE-LITERAL-NODE FORM NODE TO-TYPE ENV CONTEXT LOCATION POS)  analysis/ops.lisp [See above]

- (ANALYZE-211-SHIFT-OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]

- (ANALYZE-212-VOTE-OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]
- - (%173-WARP-SIZE)  analysis/core.lisp [See above]
- - (%SHUFFLE-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-225-BIT-REVERSE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]

- (ANALYZE-225-CONST-TABLE-REF EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-225-FFT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%225-SCRATCH-STRUCT-NAME TYPE)  autodiff.lisp [See above]
- - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - (%225-DECLARED-LOCAL-SIZE CONTEXT)  analysis/ops.lisp
- - - (%208-DECLARED-LOCAL-SIZE CONTEXT)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%225-FFT-WITH-EXCHANGE TILE N W TYPE INVERSE SCALE RE-ACC IM-ACC)  analysis/ops.lisp
- - - (%225-16BIT-REAL-P TYPE)  analysis/ops.lisp [See above]
- - - (%225-FFT-EXCHANGE-NAME TILE)  analysis/ops.lisp [See above]
- - - (%225-FFT-EXCHANGE-LET XCH N BODY)  analysis/ops.lisp [See above]
- - - (%225-FFT-EXPANSION TILE N W TYPE INVERSE SCALE RE-ACC IM-ACC &KEY XCH STORE-TYPE)  analysis/ops.lisp
- - - - (%225-FFT-STAGE-PLAN LOG2N MAX-R)  analysis/ops.lisp
- - - - (%225-CL NAME)  analysis/ops.lisp
- - - - (%226-FFT-SWIZZLE-P N W)  analysis/ops.lisp
- - - - (%226-FFT-TWIDDLE-BASE-P)  analysis/ops.lisp
- - - - (%225-TWIDDLE-TABLES N INVERSE)  analysis/ops.lisp
- - - - (%225-UL N)  analysis/ops.lisp
- - - - - (%225-CL NAME)  analysis/ops.lisp [See above]
- - - - (%225-REAL-LITERAL X TYPE)  analysis/ops.lisp
- - - - - (%225-CL NAME)  analysis/ops.lisp [See above]
- - (%225-FFT-SCALE N NORM INVERSE)  analysis/ops.lisp
- - (%225-CL NAME)  analysis/ops.lisp [See above]

- (ANALYZE-225-FFT-PLANAR EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%225-DECLARED-LOCAL-SIZE CONTEXT)  analysis/ops.lisp [See above]
- - (%225-CL NAME)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%225-FFT-WITH-EXCHANGE TILE N W TYPE INVERSE SCALE RE-ACC IM-ACC)  analysis/ops.lisp [See above]
- - (%225-FFT-SCALE N NORM INVERSE)  analysis/ops.lisp [See above]

- (ANALYZE-ACCUM-OP EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%MF-BLOCK-OF FORM ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (MICROFLOAT-BLOCK-P TYPE)  macros.lisp [See above]
- - (%185-CRISP-SYM NAME)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%ACCUM-KEY A B)  types/hierarchy.lisp [See above]
- - (ACCUM-TYPE-OF A &OPTIONAL (B A))  types/hierarchy.lisp [See above]
- - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%WIDEN-NODE NODE ACCUM LOCATION)  analysis/ops.lisp
- - - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-AREF-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-AREF-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - (%MF-BLOCK-OF FORM ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%MF-SYM FMT &REST ARGS)  analysis/ops.lisp
- - - (MICROFLOAT-BLOCK-P TYPE)  macros.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (GET-ARRAY-ELEMENT-TYPE TYPE)  analysis/structs.lisp [See above]
- - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - - (%GET-TENSOR-ALIGN TYPE)  analysis/structs.lisp
- - - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - (%GET-TENSOR-ALIGN TYPE)  analysis/structs.lisp [RECURSION]
- - - (%BUILD-TENSOR-COMPACT-FLAT-INDEX-FORM TARGET-SYM INDEX-FORMS)  analysis/structs.lisp
- - - (%BUILD-TENSOR-COMPACT-OFFSET-FLAT-INDEX-FORM TARGET-SYM INDEX-FORMS)  analysis/structs.lisp
- - - (%BUILD-TENSOR-FLAT-INDEX-FORM TARGET-SYM INDEX-FORMS)  analysis/structs.lisp
- - - (ANALYZE-FUNCTION-CALL OP EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%217-FORM-SHIFT FORM)  mma.lisp
- - - (%217-TILE-REF-NAME FORM NAMES)  mma.lisp [See above]

- (ANALYZE-ATOMIC-ADD!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-ATOMIC-DEC!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-INC!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-LOAD-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%195-CHECK-ARITY OP-NAME EXPR EXPECTED LOCATION)  analysis/ops.lisp
- - (%195-ANALYZE-ATOMIC-PLACE OP-NAME EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%195-CHECK-ATOMIC-ACCESS-ELEM OP-NAME ELEM-TYPE LOCATION)  analysis/ops.lisp
- - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-MAX!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-MIN!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-SET!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-STORE!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%195-CHECK-ARITY OP-NAME EXPR EXPECTED LOCATION)  analysis/ops.lisp [See above]
- - (%195-ANALYZE-ATOMIC-PLACE OP-NAME EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%195-CHECK-STORE-VALUE-TYPE TARGET-NODE VALUE-NODE LOCATION)  analysis/ops.lisp
- - - (%CHECK-ELEMENT-STORE-TYPE TARGET-NODE VALUE-NODE LOCATION)  analysis/structs.lisp
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - - - (%FN-NAME-IS-GRAD-P NAME)  autodiff.lisp [See above]
- - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - (TYPES-COMPATIBLE-P ARG-TYPE PARAM-TYPE)  type-checker.lisp [See above]

- (ANALYZE-ATOMIC-SUB!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-ATOMIC-XCHG!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%ANALYZE-ATOMIC-RMW-EXPRESSION OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)  analysis/ops.lisp [See above]

- (ANALYZE-AWAIT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%217-TAG-RING-AWAIT EXPR NODE)  analysis/control.lisp
- - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - - (BARRIER-LOAD-COUNT-OF BARRIER-FORM)  analysis/control.lisp
- - - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - (ANALYZE-AWAIT-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (ASYNC-BARRIER-MODE-OF BARRIER-FORM)  analysis/control.lisp [See above]
- - - (BARRIER-LOAD-COUNT-OF BARRIER-FORM)  analysis/control.lisp [See above]
- - - (BARRIER-INITIAL-PHASE-OF BARRIER-FORM)  analysis/control.lisp
- - - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - - (BARRIER-RING-COUNT-OF BARRIER-FORM)  analysis/control.lisp
- - - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-BITCAST-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-C-T-FORM EXPR ENV CONTEXT LOCATION)  analysis/compile-time.lisp
- - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - (%CT-RUN FORM ENV LOCATION &OPTIONAL TOPLEVEL-P)  analysis/compile-time.lisp
- - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - (%CT-RUN-ASSERT FORM)  analysis/compile-time.lisp
- - - - (%CT-FAIL FMT &REST ARGS)  analysis/compile-time.lisp [See above]
- - - - (CT-EVAL FORM)  analysis/compile-time.lisp [See above]
- - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]
- - - - (%CT-MESSAGE PARTS)  analysis/compile-time.lisp
- - - - - (%CT-SHOW-VALUE V)  analysis/compile-time.lisp [See above]
- - - - - (CT-EVAL FORM)  analysis/compile-time.lisp [See above]
- - - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]
- - - (%CT-RUN-OUTPUT FORM TOPLEVEL-P)  analysis/compile-time.lisp
- - - - (%CT-MESSAGE PARTS)  analysis/compile-time.lisp [See above]
- - - - (%CT-TEXT FORM)  analysis/compile-time.lisp [See above]

- (ANALYZE-COL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%083-REQUIRE-2D-TENSOR RAW-TYPE LOCATION)  analysis/structs.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]

- (ANALYZE-COMPILER-NO-OP EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-CRISP-DVEC-LITERAL EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%DVEC-INFER-COMP-TYPE ELEM-NODE LOCATION)  analysis/core.lisp
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%DVEC-ELEMENT-COMPATIBLE-P ELEM-TYPE COMP-TYPE)  analysis/core.lisp
- - - (%DVEC-INTEGRAL-TYPE-P TYPE-SYM)  analysis/core.lisp
- - - (%DVEC-FLOAT-TYPE-P TYPE-SYM)  analysis/core.lisp

- (ANALYZE-DEC!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp

- (ANALYZE-DECLARE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%DECLARATION-SPEC-NAMED-P SPEC NAME)  analysis/control.lisp [See above]
- - (%REFUSE-MISPLACED-UNROLL LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-DIE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%193-CURRENT-FUNCTION CONTEXT)  analysis/core.lisp [See above]
- - (%193-SITE-OF EXPR)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-DOTIMES+-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - (ANALYZE-DOTIMES-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (%ANALYZE-LOOP-WITH-UNROLL ANALYZER EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - (%RFL-PLUS-LOOP-P EXPR)  analysis/control.lisp
- - - - - (%RFL-HEAD-NAME FORM)  analysis/control.lisp [See above]
- - - - (%RFL-FREE-IN-FORMS-P FORMS)  analysis/control.lisp [See above]
- - - - (%RFL-HEAD-NAME FORM)  analysis/control.lisp [See above]
- - - - (%SPLIT-LOOP-BODY-DECLARATIONS BODY-FORMS HEAD LOCATION)  analysis/control.lisp
- - - - - (%DECLARATION-SPEC-NAMED-P SPEC NAME)  analysis/control.lisp [See above]
- - - - - (%PARSE-UNROLL-SPEC SPEC HEAD LOCATION)  analysis/control.lisp
- - - - (%RESOLVE-UNROLL-SPEC SPEC NODE HEAD ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - (%LOOP-TRIP-COUNT-CONSTANT-P NODE)  analysis/control.lisp
- - - - - (%STREAM-ELEMENT-BYTES VEC-FORM ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%194-JUDGE-LOOP RECORD)  analysis/control.lisp

- (ANALYZE-DVEC-COMPONENT-REF EXPR ENV CONTEXT LOCATION)  analysis/core.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%DVEC-TYPE-LOOKUP TYPE-SYM)  analysis/core.lisp [See above]
- - (ANALYZE-FUNCTION-CALL OP EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%DVEC-CHECK-CELL-WRITE-ACCESS AREF-NODE LOCATION)  analysis/core.lisp
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]

- (ANALYZE-EVAL-WHEN EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-EXTRACT-STRUCT-MEMBER-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%MEMBER-ACCESS-STRUCT-NAME OBJ-TYPE)  structs.lisp [See above]
- - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]

- (ANALYZE-FILL-TILE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TENSOR-TYPE-P TYPE)  analysis/structs.lisp
- - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]

- (ANALYZE-FUNCALL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-FUNCTION-LITERAL EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-GENERIC-AS-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - (FIND-BRAND-FOR-OWNER BRAND-NAME OWNER-TYPE)  types/brand.lisp [See above]
- - (BRAND-ACTIVE-P BRAND-DEF)  types/brand.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-GET-POINTER EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-GET-STRUCT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (%SOA-OPERAND-PARTS FORM ENV CONTEXT LOCATION WHO)  analysis/structs.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-GLOBAL-SCRATCH-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-GRID-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%EXPAND-GRID-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-HARDWARE-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%HARDWARE-STRIDE-PARSE EXPR)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp [See above]
- - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - (%EXPAND-HARDWARE-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-HW-OP-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%HW-SAT-INTERIOR-RESULT-TYPE ARG-TYPES LOCATION)  analysis/ops.lisp
- - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - (%HW-FAIL LOCATION FMT &REST ARGS)  analysis/ops.lisp
- - - (%HW-TYPE-NAMED BASE-NAME LANES)  analysis/ops.lisp [See above]
- - (%HW-OP-RESULT-TYPE OP ARG-TYPES LOCATION)  analysis/ops.lisp
- - - (%HW-FAIL LOCATION FMT &REST ARGS)  analysis/ops.lisp [See above]
- - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - (%HW-CHECK-MULTIPLIER-ACCUMULATOR OP A-TYPE B-TYPE C-TYPE LOCATION FAMILY)  analysis/ops.lisp
- - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - (%HW-FAIL LOCATION FMT &REST ARGS)  analysis/ops.lisp [See above]
- - - (%HW-UNSIGNED-COUNTERPART TYPE-NAME)  analysis/ops.lisp
- - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - (%HW-TYPE-NAMED BASE-NAME LANES)  analysis/ops.lisp [See above]

- (ANALYZE-INC!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp

- (ANALYZE-INNER-DIMENSION EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-INSERT-STRUCT-MEMBER-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%MEMBER-ACCESS-STRUCT-NAME OBJ-TYPE)  structs.lisp [See above]
- - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - (TYPES-COMPATIBLE-P ARG-TYPE PARAM-TYPE)  type-checker.lisp [See above]

- (ANALYZE-IS-SET-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]

- (ANALYZE-LBS-FROM-BITS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%LBS-VALUE-TYPE-OR-REFUSE NODE WHAT LOCATION)  analysis/ops.lisp
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-LBS-INTEGER-ADJOINT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%LBS-VALUE-TYPE-OR-REFUSE NODE WHAT LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-LBS-TO-BITS EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%LBS-VALUE-TYPE-OR-REFUSE NODE WHAT LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-LENGTH-TILDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (UNMANGLE-TEMPLATE-STRUCT-NAME SYMBOL)  mangling.lisp [See above]
- - (%SOA-VECTOR-PARTS TYPE)  metadata.lisp [See above]
- - (ANALYZE-FUNCTION-CALL OP EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%ARRAY-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-LOAD-FRAGMENT-A EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-LOAD-FRAGMENT-A-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - - (%COOP-LAYOUT-OF TENSOR-NODE)  mma.lisp
- - - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%GET-TENSOR-CT CANON)  analysis/structs.lisp [See above]
- - - - (%COOP-REFUSE-COL-MAJOR TENSOR-NODE)  mma.lisp
- - - - - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp [See above]
- - - (%FRAG-SRC-DERIVED-P PROBE ELEM)  mma.lisp
- - - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%NVVM-FRAG-RECORD OPERAND ELEM)  mma.lisp
- - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - (%216-LDMATRIX-ELIGIBLE-P SRC PROBE ELEM OPERAND CONTEXT)  mma.lisp
- - - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%GET-TENSOR-CT CANON)  analysis/structs.lisp [See above]
- - - (%198-TILE-STATIC-DIMS TILE-FORM RANK CONTEXT)  analysis/control.lisp
- - - - (%196-STATIC-TILE-DIMS TILE-FORM RANK)  analysis/control.lisp
- - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (%216-LDMATRIX-NODE OPERAND SRC PROBE ELEM COORDS ENV CONTEXT LOCATION)  mma.lisp
- - - (%216-LDMATRIX-NODE-BASE OPERAND SRC PROBE ELEM COORDS ENV CONTEXT LOCATION)  mma.lisp
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%NVVM-FRAG-RECORD OPERAND ELEM)  mma.lisp [See above]
- - - (%217-FORM-SHIFT FORM)  mma.lisp [See above]

- (ANALYZE-LOAD-FRAGMENT-ACC EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%SPV-NOTE-REGISTER-FRAGMENT ROWS COLS CONTEXT LOCATION &OPTIONAL (ELEM
                                                                       'FLOAT))  mma.lisp
- - - (%ELEM-BYTES ELEM)  mma.lisp
- - - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - (%COOP-LAYOUT-OF TENSOR-NODE)  mma.lisp [See above]
- - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (%PTX-NOTE-REGISTER-DEMAND REGS CONTEXT LOCATION)  mma.lisp
- - - (%PTX-NOTE-REGISTER-DEMAND-KEYED REGS CONTEXT KEY)  mma.lisp

- (ANALYZE-LOAD-FRAGMENT-B EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-LOAD-FRAGMENT-B-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - - (%COOP-LAYOUT-OF TENSOR-NODE)  mma.lisp [See above]
- - - (%FRAG-SRC-DERIVED-P PROBE ELEM)  mma.lisp [See above]
- - - (%NVVM-FRAG-RECORD OPERAND ELEM)  mma.lisp [See above]
- - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - (%216-LDMATRIX-ELIGIBLE-P SRC PROBE ELEM OPERAND CONTEXT)  mma.lisp [See above]
- - (%216-LDMATRIX-NODE OPERAND SRC PROBE ELEM COORDS ENV CONTEXT LOCATION)  mma.lisp [See above]

- (ANALYZE-LOAD-LOCAL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TENSOR-TYPE-P TYPE)  analysis/structs.lisp [See above]
- - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - (ANALYZE-LOAD-TILE-AT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - - (ASYNC-BARRIER-MODE-OF BARRIER-FORM)  analysis/control.lisp [See above]
- - - (ANALYZE-LOAD-TILE-AT-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - (%REFUSE-PER-OPERATION-CACHE OP-NAME KEY-ARGS LOCATION)  analysis/control.lisp [See above]
- - - - (%TLC-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp [See above]
- - - - (%TLC-CHECK-ELEM-MATCH SRC TILE ENV OP-NAME LOCATION)  analysis/control.lisp
- - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - (GET-ARRAY-ELEMENT-TYPE TYPE)  analysis/structs.lisp [See above]
- - - - - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - - - - (%208-SYM= X NAME)  mma.lisp [See above]
- - - - - (%TLC-CHECK-ELEM-MATCH-BASE SRC TILE ENV OP-NAME LOCATION)  analysis/control.lisp
- - - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - - - (GET-ARRAY-ELEMENT-TYPE TYPE)  analysis/structs.lisp [See above]
- - - - - - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp [See above]
- - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - (ASYNC-BARRIER-MODE-OF BARRIER-FORM)  analysis/control.lisp [See above]
- - - - (%WARP-SPEC-CHECK-BLOCK-ONLY OP-NAME MODE LOCATION)  analysis/control.lisp [See above]
- - - - (%ANALYZE-NVVM-TMA-LOAD-TILE-AT EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - (%217-FORM-SHIFT FORM)  mma.lisp [See above]
- - - - - (%ANALYZE-NVVM-TMA-LOAD-TILE-AT-MULTICAST EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - - (%ANALYZE-NVVM-TMA-LOAD-TILE-AT-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - - - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - (%198-SWIZZLE-128B-P SWIZZLE)  analysis/control.lisp
- - - - - (%198-TILE-STATIC-DIMS TILE-FORM RANK CONTEXT)  analysis/control.lisp [See above]
- - - - - (%198-TMA-SPLIT DIMS ELEM-BYTES)  analysis/control.lisp [See above]
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (%EXPAND-LOAD-TILE-AT-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - (%TLC-TRANSPOSE-PERMUTATION N TRANSPOSE-FORM LOCATION)  analysis/control.lisp [See above]
- - - - - (%TLC-SOURCE-COORD-EXPRS N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)  analysis/control.lisp [See above]
- - - - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp [See above]
- - - - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp [See above]
- - - - (%196-CP-ASYNC-VEC-WIDTH TILE-FORM ENV CONTEXT LOCATION)  analysis/control.lisp
- - - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - - (GET-ARRAY-ELEMENT-TYPE TYPE)  analysis/structs.lisp [See above]
- - - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%196-EXPAND-ASYNC-LOAD-TILE-VEC-FORM EXPR LOCATION VEC &OPTIONAL STATIC-DIMS)  analysis/control.lisp
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp [See above]
- - - - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp [See above]
- - - - (%196-STATIC-TILE-DIMS TILE-FORM RANK)  analysis/control.lisp [See above]
- - - - (%EXPAND-ASYNC-LOAD-TILE-AT-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - - - - (%TLC-TRANSPOSE-PERMUTATION N TRANSPOSE-FORM LOCATION)  analysis/control.lisp [See above]
- - - - - (%TLC-SOURCE-COORD-EXPRS N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)  analysis/control.lisp [See above]
- - - - - (%TLC-ALL-IN-BOUNDS-FORM N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)  analysis/control.lisp [See above]
- - - - - (%TLC-COOP-LOOP-SKELETON N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS LID-SYMS LWS-SYMS INNER-FORM CL-PKG)  analysis/control.lisp [See above]
- - - - (%EXPAND-SPIRV-ASYNC-LOAD-TILE-AT-FORM EXPR LOCATION)  analysis/control.lisp
- - - - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]

- (ANALYZE-LOAD-TILE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%MULTICAST-REQUESTED-P KEY-ARGS)  analysis/control.lisp
- - - (%EXTRACT-KEY-ARG KEY-ARGS KEYWORD DEFAULT)  analysis/control.lisp [See above]
- - (%VALIDATE-MULTICAST-REQUEST GRID-LIST LOCATION)  analysis/control.lisp
- - - (%MULTICAST-AXIS-PLAN DIMS GRID-LIST LOCATION &KEY (ERRORP T))  analysis/control.lisp
- - - - (%FORM-MENTIONS-SYMBOL-P FORM SYM)  analysis/control.lisp
- - - - - (%FORM-MENTIONS-SYMBOL-P FORM SYM)  analysis/control.lisp [RECURSION]
- - - - (%MULTICAST-GROUP-EXTENT DIMS GROUP-AXES)  analysis/control.lisp
- - - - (%MULTICAST-MASK-PATTERN DIMS GROUP-AXES)  analysis/control.lisp
- - - - - (%CLUSTER-AXIS-STRIDES DIMS)  analysis/control.lisp [See above]
- - (ANALYZE-LOAD-TILE-AT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-LOG-MESSAGE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%193-SITE-OF EXPR)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%193-LOG-KIND TYPE)  analysis/ops.lisp

- (ANALYZE-LOOP-SOA-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%SOA-OPERAND-PARTS FORM ENV CONTEXT LOCATION WHO)  analysis/structs.lisp [See above]
- - (%SOA-RUNTIME-MEMBERS STRUCT-DEF)  types/validation.lisp [See above]
- - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-LOOP-VARIANT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%ANALYZE-LOOP-WITH-UNROLL ANALYZER EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-LOOP-VECTOR-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%EXPAND-LOOP-VECTOR-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-MAKE-ASYNC-BARRIER-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-MAKE-ASYNC-BARRIER-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (%PARSE-ASYNC-BARRIER-KEYS EXPR LOCATION)  analysis/control.lisp
- - - - (%ARCH-SUPPORTS-BLOCK-P ARCH)  types/registry.lisp [See above]
- - - - (RESOLVED-TARGET-ARCH)  types/registry.lisp [See above]

- (ANALYZE-MAKE-ASYNC-BARRIER-RING-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-MAKE-ASYNC-BARRIER-RING-EXPRESSION-BASE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (%PARSE-ASYNC-BARRIER-KEYS EXPR LOCATION)  analysis/control.lisp [See above]
- - - (%CHECK-BARRIER-RING-ARRIVALS ARRIVALS BMODE LOCATION)  analysis/control.lisp

- (ANALYZE-MAKE-C-HANDLE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-MAKE-REGISTER-FRAGMENT EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (%SPV-NOTE-REGISTER-FRAGMENT ROWS COLS CONTEXT LOCATION &OPTIONAL (ELEM
                                                                       'FLOAT))  mma.lisp [See above]
- - (%ELEM-COOP-TYPE ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]
- - (%PTX-NOTE-REGISTER-DEMAND REGS CONTEXT LOCATION)  mma.lisp [See above]
- - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (%FRAG-RECORD-FOR-ACC ELEM)  mma.lisp
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%ELEM-PRIM-NAME ELEM)  mma.lisp [See above]
- - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]

- (ANALYZE-MAKE-REGISTER-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%ENSURE-REGISTER-TILE-TYPE M N &OPTIONAL (ELEM 'FLOAT))  mma.lisp
- - - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]
- - - (%REGISTER-TILE-DIMS-MUST-DIVIDE M N LOCATION &OPTIONAL (FR 16) (FC 8))  mma.lisp [See above]
- - - (%REGISTER-TILE-TYPE-NAME M N &OPTIONAL (ELEM 'FLOAT))  mma.lisp
- - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - - (%FRAG-RECORD-FOR-ACC ELEM)  mma.lisp [See above]
- - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]
- - (%NORMALIZE-WARP-MASK MASK LOCATION)  mma.lisp [See above]
- - (%WARP-MASK-UNQUOTE V)  mma.lisp [See above]
- - (%VALIDATE-WARP-MASK MASK NFRAGS N-WARPS M N LOCATION &OPTIONAL DIVISOR)  mma.lisp [See above]
- - (%RESOLVE-WORKGROUP-WARP-COUNT CONTEXT)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-MAKE-TCGEN05-ACCUMULATOR EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%TCGEN05-REQUIRE-ARCH FORM-NAME LOCATION)  mma.lisp
- - - (%TCGEN05-ARCH-OK-P)  mma.lisp
- - - - (PTX-COMPUTE-CAPABILITY-STRING)  types/registry.lisp [See above]
- - - (PTX-COMPUTE-CAPABILITY-STRING)  types/registry.lisp [See above]
- - (%208-ACC-ELEM ELEM FORM-NAME LOCATION)  mma.lisp
- - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - (%TCGEN05-CHECK-ACC-SHAPE M N LOCATION)  mma.lisp
- - (%208-KERNEL-KEY CONTEXT)  mma.lisp [See above]
- - (%208-KERNEL-INFO KEY)  mma.lisp [See above]
- - (%ENSURE-TCGEN05-ACC-TYPE M N ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-MAKE-TCGEN05-ACCUMULATOR-RING EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%TCGEN05-REQUIRE-ARCH FORM-NAME LOCATION)  mma.lisp [See above]
- - (%208-ACC-ELEM ELEM FORM-NAME LOCATION)  mma.lisp [See above]
- - (%TCGEN05-CHECK-ACC-SHAPE M N LOCATION)  mma.lisp [See above]
- - (%ENSURE-TCGEN05-ACC-TYPE M N ELEM)  mma.lisp [See above]
- - (%208-ASSIGN-COLUMNS CONTEXT LOCATION NCOLS FORM-NAME)  mma.lisp [See above]
- - (%ENSURE-TCGEN05-RING-TYPE M N ELEM COUNT)  mma.lisp
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-MAKE-VIEW-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%MV-RESOLVE-SRC-TYPE SRC-TYPE)  analysis/core.lisp [See above]
- - (%MV-SOURCE-HEAD CANON)  analysis/structs.lisp [See above]
- - (%MV-PARSE-KWARGS KWARG-LIST)  analysis/structs.lisp
- - (%MV-EVAL-INTEGER FORM)  analysis/structs.lisp
- - (%MV-SOURCE-ADDR CANON)  analysis/structs.lisp [See above]
- - (%MV-CHECK-RESTRICTIONS OP SRC-CANON NEW-ELEM LOCATION)  analysis/structs.lisp
- - - (%MV-SOURCE-ELEM CANON)  analysis/structs.lisp
- - - (%MV-SOURCE-ALIGN CANON)  analysis/structs.lisp [See above]
- - - (%MV-IS-STRUCT-ELEM ELEM-TYPE)  analysis/structs.lisp
- - (%MV-RESULT-CELL-TYPE NEW-ELEM ADDR)  analysis/structs.lisp
- - (%MV-SOURCE-ALIGN CANON)  analysis/structs.lisp [See above]
- - (%MV-RESULT-ALIGN SRC-ALIGN EXPLICIT-STRIDES-P COL-MAJOR-P)  analysis/structs.lisp
- - (%MV-RESULT-TENSOR-TYPE NEW-ELEM RANK ADDR ALIGN &OPTIONAL (CT LAST))  analysis/structs.lisp [See above]
- - (%MV-EVAL-LIST FORM)  analysis/structs.lisp
- - (%MV-COL-MAJOR-STRIDES EXTENTS)  analysis/structs.lisp
- - (%MV-ROW-MAJOR-STRIDES EXTENTS)  analysis/structs.lisp [See above]

- (ANALYZE-MAKE-WGMMA-ACCUMULATOR EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - (%CHECK-WGMMA-SHAPE SHAPE LOCATION &OPTIONAL SWIZZLE ELEM)  mma.lisp
- - - (%WGMMA-SHAPES-OF-PROFILE)  mma.lisp
- - - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - (%CHECK-WGMMA-SHAPE-AGAINST-PROFILE SHAPE SHAPES LOCATION SWIZZLE ELEM)  mma.lisp
- - - - (%MMA-SHAPE-ENTRY-DIMS ENTRY)  mma.lisp [See above]
- - - (%CHECK-WGMMA-SHAPE-AGAINST-ISA SHAPE LOCATION SWIZZLE ELEM)  mma.lisp
- - - - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp [See above]
- - (%WGMMA-ACC-FIT-CHECK M N LOCATION)  mma.lisp
- - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - - (%HP-REGISTERS-PER-THREAD-DEFAULT &OPTIONAL (PROFILE
                                                   (ACTIVE-HARDWARE-PROFILE)))  hardware-profile.lisp [See above]
- - (%PTX-NOTE-REGISTER-DEMAND-KEYED REGS CONTEXT KEY)  mma.lisp [See above]
- - (%ENSURE-WGMMA-ACC-TYPE N &OPTIONAL (ELEM 'FLOAT))  mma.lisp
- - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%WGMMA-ACC-TYPE-NAME N &OPTIONAL (ELEM 'FLOAT))  mma.lisp
- - - - (%CANONICAL-ELEM ELEM)  mma.lisp [See above]
- - - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-MAP-ELEMENTS EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%208-SOURCE-TYPE SRC ENV CONTEXT LOCATION)  mma.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (%MAP-ELEMENTS-CHECK-UNARY FN-FORM LOCATION)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%MAP-ELEMENTS-FRAGMENT-FIELDS FRAG-TYPE)  analysis/control.lisp [See above]
- - (%MAP-ELEMENTS-COOP-DIMS TY)  mma.lisp [See above]
- - (%MMA-OPERAND-FRAGMENT-P TY COOP-DIMS)  analysis/control.lisp
- - (%MAP-ELEMENTS-CALL FN-FORM ARG-FORM)  mma.lisp [See above]

- (ANALYZE-MAP-ELEMENTS-VJP EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%MAP-ELEMENTS-FRAGMENT-FIELDS FRAG-TYPE)  analysis/control.lisp [See above]
- - (%MAP-ELEMENTS-COOP-DIMS TY)  mma.lisp [See above]
- - (%MAP-ELEMENTS-FN-NAME FN-FORM)  mma.lisp [See above]

- (ANALYZE-MATRIX-MULTIPLY-TILE-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%MMTS-PARSE EXPR LOCATION)  analysis/control.lisp [See above]
- - (%MMTS-LET-ACCUMULATOR-ENTRY C-TILE BODY LOCATION)  analysis/control.lisp [See above]
- - (%REGISTER-TILE-INIT-FORM-P FORM)  mma.lisp [See above]
- - (%208-SOURCE-TYPE SRC ENV CONTEXT LOCATION)  mma.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%MMTS-LOWER C-FORM C-TILE TILE-SPEC K-FORM K-STEP GRID-Y GRID-X GRID-K BODY LOCATION &OPTIONAL (RESET-VALUE
                                                                                                     0.0))  analysis/control.lisp [See above]

- (ANALYZE-MF-BLOCK-SCALE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%MF-SYM FMT &REST ARGS)  analysis/ops.lisp [See above]

- (ANALYZE-MF-STE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%MF-SYM FMT &REST ARGS)  analysis/ops.lisp [See above]

- (ANALYZE-MMA-ACCUMULATE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%CHECK-MMA-ELEMENT-FAMILY A B C LOCATION)  mma.lisp
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%INT-OPERAND-P ELEM)  mma.lisp [See above]
- - - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]
- - - (%ELEM-SIGNED-P ELEM)  mma.lisp [See above]
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]

- (ANALYZE-MMA-ACCUMULATE-VIA-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%CHECK-MMA-SHAPE MMA-SHAPE LOCATION)  mma.lisp
- - - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - (%CHECK-INT-MMA-K MMA-SHAPE A ENV CONTEXT LOCATION)  mma.lisp
- - - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (%INT-OPERAND-P ELEM)  mma.lisp [See above]
- - - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%REGISTER-TILE-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (%ACC-FRAG-MN ELEM)  mma.lisp [See above]

- (ANALYZE-MOD-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%185-REM-OR-MOD EXPR ENV CONTEXT LOCATION MODE)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%185-FLOAT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]
- - - (%185-COERCE-LITERAL-NODE FORM NODE TO-TYPE ENV CONTEXT LOCATION POS)  analysis/ops.lisp [See above]
- - - (%185-TRUNC-REM-EXPANSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-NESTED-DEF-FUNCTION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [See above]

- (ANALYZE-NOT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%219-TRUTH-OPERAND EXPR ENV CONTEXT LOCATION WHAT)  analysis/ops.lisp
- - - (%REQUIRE-ARITY EXPR WANT OP-STRING LOCATION)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%219-REFUSE-FLOAT-CONDITION NODE WHAT LOCATION)  analysis/ops.lisp
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-OUTER-DIMENSIONS-EXPRESSION EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-PREFETCH-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%REFUSE-PER-OPERATION-CACHE OP-NAME KEY-ARGS LOCATION)  analysis/control.lisp [See above]
- - (ACTIVE-HARDWARE-PROFILE)  hardware-profile.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%COOP-LAYOUT-OF TENSOR-NODE)  mma.lisp [See above]
- - (%RESOLVE-WORKGROUP-WARP-COUNT CONTEXT)  mma.lisp [See above]
- - (%ELEM-BYTES ELEM)  mma.lisp [See above]
- - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - (%PREFETCH-BLOCK-SHAPE ELEM-BYTES LOCATION)  mma.lisp
- - (%PREFETCH-WARP-PLAN H W BR BC N-WARPS LOCATION)  mma.lisp

- (ANALYZE-PROGN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%STRIP-EXECUTION-CONTEXT-DECLARES BODY-FORMS)  analysis/control.lisp [See above]
- - (%CHECK-CONTEXT-DECLARATIONS DECL-SPECS LOCATION)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-PROVABLY-DIVERGENT? EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]

- (ANALYZE-PROVABLY-UNIFORM? EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]

- (ANALYZE-Q-RAW-FLOAT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]

- (ANALYZE-Q-STE EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%185-CRISP-SYM NAME)  analysis/ops.lisp [See above]
- - (%QINT-RANGE TARGET)  analysis/ops.lisp
- - - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]

- (ANALYZE-QUOTE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-REM-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%185-REM-OR-MOD EXPR ENV CONTEXT LOCATION MODE)  analysis/ops.lisp [See above]

- (ANALYZE-RETURN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - (SEMANTIC-NODE-SOURCE-LOCATION NODE)  analysis/core.lisp [See above]
- - (%UNIFORMITY-JOIN STATES)  analysis/core.lisp [See above]
- - (%194-CURRENT-LEVEL)  analysis/core.lisp
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]

- (ANALYZE-RETURN-FROM-LOOP-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp

- (ANALYZE-ROUNDING-DIVISION-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%185-INT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]
- - (%185-FLOAT-CATEGORY-P TYPE-NAME)  analysis/ops.lisp [See above]
- - (%185-ANALYZE-INT-OPERANDS OP-NAME A-FORM B-FORM ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-ROW-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%083-REQUIRE-2D-TENSOR RAW-TYPE LOCATION)  analysis/structs.lisp [See above]

- (ANALYZE-SCALED-FLOAT-CAST EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%MF-BLOCK-OF FORM ENV CONTEXT LOCATION)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%MF-SYM FMT &REST ARGS)  analysis/ops.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (ANALYZE-CAST-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-SCRATCH-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-SCRATCH-TENSOR-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (%SCRATCH-TENSOR-CANONICAL-SPEC OP ARGS)  analysis/structs.lisp [See above]
- - (%225-ENSURE-TEMPLATE-STRUCT-INSTANTIATED TYPE)  types/validation.lisp [See above]
- - (%EXTRACT-SCRATCH-SIZE-EXPR OP ARGS)  analysis/structs.lisp [See above]
- - (%225-RECORD-SCRATCH-TILE CONTEXT N ELEM LAYOUT AS)  analysis/structs.lisp [See above]
- - (VALID-PARAMETERIZED-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-SET!-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%ANALYZE-SET!-SIMPLE-VARIABLE TARGET-FORM VALUE-NODE ENV LOCATION)  analysis/structs.lisp
- - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (TYPES-COMPATIBLE-P ARG-TYPE PARAM-TYPE)  type-checker.lisp [See above]
- - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - - (%194-CURRENT-LEVEL)  analysis/core.lisp [See above]
- - (%ANALYZE-SET!-CALL-ACCESSOR TARGET-FORM VALUE-NODE ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (TYPES-LIST-COMPATIBLE-P ARG-TYPES PARAM-TYPES)  type-checker.lisp [See above]
- - - (ENSURE-TEMPLATE-INSTANTIATION NAME EXPLICIT-ARG-TYPES COMPILER-CALLBACK)  templates.lisp [See above]
- - - (%CHECK-AREF-BOUNDARY-MUTATION AREF-NODE LOCATION)  analysis/core.lisp
- - - (%CHECK-ELEMENT-STORE-TYPE TARGET-NODE VALUE-NODE LOCATION)  analysis/structs.lisp [See above]
- - - (%ANALYZE-SET!-STRUCT-ACCESSOR OP ARG-NODES VALUE-NODE ENV CONTEXT LOCATION TARGET-FORM)  analysis/structs.lisp
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%CHECK-STRUCT-BOUNDARY-MUTATION STRUCT-NODE ENV CONTEXT LOCATION)  analysis/core.lisp
- - - - - (FIND-VARIABLE-IN-ENV NAME ENV)  analysis/core.lisp [See above]
- - - - (GET-STRUCT-MEMBER-INDEX STRUCT-TYPE-NAME MEMBER-NAME)  analysis/structs.lisp
- - - - - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - - - - (FIND-STRUCT-DEFINITION-BY-NAME NAME-OR-SYMBOL)  structs.lisp [See above]
- - - (%224-SOA-MEMBER-SET-TARGET OP ARG-NODES TARGET-FORM ENV CONTEXT LOCATION)  analysis/structs.lisp
- - - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%222-SOA-MEMBER-ACCESS OP MEMBER-NAME EXPR OBJ-TYPE ENV CONTEXT LOCATION)  analysis/structs.lisp [See above]

- (ANALYZE-SIGNAL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%CLUSTER-BARRIER-P BARRIER-FORM)  analysis/control.lisp
- - - (%BARRIER-RING-FORM-P FORM)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-SIZEOF-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [See above]
- - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-STATIC-IF-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-IF-EXPRESSION-IMPL EXPR ENV CONTEXT LOCATION &KEY ENFORCE-CONSTANT)  analysis/control.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (TRY-CONSTANT-FOLD NODE)  analysis/ops.lisp [See above]
- - - (%219-REFUSE-FLOAT-CONDITION NODE WHAT LOCATION)  analysis/ops.lisp [See above]
- - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - - (%194-LEVEL U)  analysis/core.lisp [See above]
- - - (%194-MEET A B)  analysis/core.lisp [See above]
- - - (%IF-MISSING-ELSE-IS-FALSE-P EXPR THEN-NODE)  analysis/control.lisp
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (GET-PROMOTED-TYPE TYPE-A-NAME TYPE-B-NAME)  type-checker.lisp [See above]
- - - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (ENSURE-BRANCH-COMPATIBILITY THEN-NODE ELSE-NODE LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-STORE-FRAGMENT EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%196-PEEL-STORE-CONVERSION SRC)  mma.lisp [See above]
- - (%SPV-MMA-SHAPE &OPTIONAL ELEM)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%COOP-LAYOUT-OF TENSOR-NODE)  mma.lisp [See above]
- - (%STORE-FRAG-ELEM-CAST ELEM FORM)  mma.lisp [See above]
- - (%196-WRAP-CONVERSION CONVERT FORM)  mma.lisp [See above]
- - (%MMA-ELEM-BITS ELEM)  mma.lisp [See above]

- (ANALYZE-STORE-GLOBAL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TENSOR-TYPE-P TYPE)  analysis/structs.lisp [See above]
- - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - (ANALYZE-STORE-TILE-AT-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-STRUCT-CONSTRUCTION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (%SPLIT-CT-PROPS-ARGS ARGS)  structs.lisp
- - (LOOKUP-STRUCT-DEFINITION TYPE-NAME)  structs.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (TYPE-EQUAL-P T1 T2)  types/validation.lisp [See above]
- - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - (TYPES-ASSIGNABLE-P SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp
- - - (TYPES-EQUIVALENT-P T1 T2)  types/validation.lisp [See above]
- - - (%CT-QUALIFIED-ARG-FITS-BARE-PARAM-P ARG-TYPE PARAM-TYPE)  types/hierarchy.lisp [See above]
- - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp [See above]
- - (IS-BRAND-TYPE-P TYPE-NAME)  types/brand.lisp [See above]
- - (NUMERIC-TYPE-CATEGORY TYPE-NAME)  analysis/structs.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]

- (ANALYZE-SUB-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-TCGEN05-ACCUMULATE-VIA-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-TCGEN05-ACCUMULATE-VIA-TILE-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (%TCGEN05-REQUIRE-ARCH FORM-NAME LOCATION)  mma.lisp [See above]
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - (%TCGEN05-CHECK-ACC-SHAPE M N LOCATION)  mma.lisp [See above]
- - - (%ELEM-INTEGER-P ELEM)  mma.lisp [See above]
- - - (%CHECK-MMA-ELEMENT-FAMILY A B C LOCATION)  mma.lisp [See above]
- - - (%208-MMA-KIND ELEM)  mma.lisp [See above]
- - - (%TCGEN05-16BIT-ELEM-P ELEM)  mma.lisp
- - - (%MMA-OPERAND-EXTENT REF TILES WHICH)  mma.lisp
- - - - (%RESOLVE-TILE-REF REF TILES)  mma.lisp
- - - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - - - (%HEAD-NAME-EQ HEAD NAME)  mma.lisp [See above]
- - (%TCGEN05-REQUIRE-ARCH FORM-NAME LOCATION)  mma.lisp [See above]
- - (%208-BLOCK-INFO ELEM)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%TCGEN05-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - (%208-ACC-INT-P ACC-TYPE)  mma.lisp [See above]
- - (%208-BLOCK-STEP INFO)  mma.lisp [See above]

- (ANALYZE-TCGEN05-COMMIT EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%TCGEN05-REQUIRE-ARCH FORM-NAME LOCATION)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%208-ISSUE-WARP)  mma.lisp [See above]

- (ANALYZE-TEMPLATE-INSTANTIATION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-TENSOR-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%RESOLVE-TENSOR-FORM-CT TENSOR-FORM TYPE-RESOLVER-FN)  macros.lisp [See above]
- - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp [See above]
- - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - (%EXPAND-TENSOR-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-TILE-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%TILE-STRIDE-PARSE EXPR)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TENSOR-STRIDE-RESOLVE-CT EXPR TYPE-RESOLVER-FN LOCATION)  macros.lisp [See above]
- - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - (%EXPAND-TILE-STRIDE-FORM EXPR CT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-TO-BOOL-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%219-TRUTH-OPERAND EXPR ENV CONTEXT LOCATION WHAT)  analysis/ops.lisp [See above]
- - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]

- (ANALYZE-TO-Q-NARROW EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (%QINT-NARROW-NODE TARGET ACC MULTIPLIER OP LOCATION)  analysis/ops.lisp
- - - (%QINT-FLOAT-OPERAND NODE WHAT OP LOCATION)  analysis/ops.lisp
- - - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]
- - - - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (%QINT-ROUND-NODE TARGET VALUE LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-TO-QINT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%REFUSE-FLOAT-INTO-QINT TARGET SOURCE-TYPE LOCATION)  analysis/ops.lisp
- - - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%QINT-NARROW-NODE TARGET ACC MULTIPLIER OP LOCATION)  analysis/ops.lisp [See above]
- - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%QINT-FLOAT-OPERAND NODE WHAT OP LOCATION)  analysis/ops.lisp [See above]
- - (GET-PROMOTED-TYPE TYPE-A-NAME TYPE-B-NAME)  type-checker.lisp [See above]
- - (%QINT-ROUND-NODE TARGET VALUE LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-TO-SAT EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]
- - (%HW-TYPE-PARTS TYPE-NAME)  analysis/ops.lisp [See above]

- (ANALYZE-TO-WARP-UNIFORM EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%SHUFFLE-CHECK-NOT-DIVERGENT OP-NAME LOCATION)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%BOOL-TYPE-P TYPE)  types/registry.lisp [See above]
- - (CREATE-IMPLICIT-CAST NODE TARGET-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]

- (ANALYZE-TO-WORKGROUP-UNIFORM EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%194-NOTE KIND NAME LOCATION &OPTIONAL NESTED)  analysis/control.lisp [See above]
- - (%194-BARRIER-REFUSAL NAME-STR SCOPE-WORD LOCATION)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-TRANSPOSE-BANG-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-TRANSPOSE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/structs.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%083-REQUIRE-2D-TENSOR RAW-TYPE LOCATION)  analysis/structs.lisp [See above]
- - (%GET-TENSOR-CT CANON)  analysis/structs.lisp [See above]

- (ANALYZE-TRUNCATE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-UNIFORMITY-STATE EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]

- (ANALYZE-UNLESS+-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-IF+-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (TRY-CONSTANT-FOLD NODE)  analysis/ops.lisp [See above]
- - - (CALCULATE-UNIFORMITY-STATE NODE ENV)  analysis/core.lisp [See above]
- - - (ANALYZE-%UNIFORM-IF-IMPL EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]
- - (IF+ TEST THEN &OPTIONAL ELSE)  macros.lisp

- (ANALYZE-UNLESS-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-IF-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - - (ANALYZE-IF-EXPRESSION-IMPL EXPR ENV CONTEXT LOCATION &KEY ENFORCE-CONSTANT)  analysis/control.lisp [See above]

- (ANALYZE-VALUE-CAST-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%REFUSE-FLOAT-INTO-QINT TARGET SOURCE-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-WGMMA-ACCUMULATE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (ANALYZE-WGMMA-ACCUMULATE-BASE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - - (%GET-TENSOR-ARITY TYPE)  analysis/structs.lisp [See above]
- - - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - - (%WGMMA-ACC-TYPE-P TYPE-NAME)  mma.lisp [See above]
- - - (%CHECK-MMA-ELEMENT-FAMILY A B C LOCATION)  mma.lisp [See above]
- - - (%WGMMA-ACC-ELEM ACC-TYPE)  mma.lisp [See above]
- - - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp [See above]

- (ANALYZE-WGMMA-ACCUMULATE-VIA-TILE EXPR ENV CONTEXT LOCATION)  mma.lisp
- - (%COOP-ELEM-OF TENSOR-NODE)  mma.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%CHECK-WGMMA-SHAPE SHAPE LOCATION &OPTIONAL SWIZZLE ELEM)  mma.lisp [See above]
- - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp [See above]
- - (%198-SWIZZLE-128B-P SWIZZLE)  analysis/control.lisp [See above]
- - (%CHECK-WGMMA-OPERANDS SHAPE A B LOCATION ELEM SWIZZLE &OPTIONAL (B-MAJOR K))  mma.lisp
- - - (%MMA-OPERAND-EXTENT REF TILES WHICH)  mma.lisp [See above]
- - - (%WGMMA-K-PER-SLICE ELEM)  mma.lisp [See above]

- (ANALYZE-WHEN+-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-IF+-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]
- - (IF+ TEST THEN &OPTIONAL ELSE)  macros.lisp [See above]

- (ANALYZE-WHEN-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-IF-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp [See above]

- (ANALYZE-WHILE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (ANALYZE-BODY-EXPRESSIONS BODY-LIST ENV CONTEXT LOCATION)  analysis/core.lisp [See above]

- (ANALYZE-WIDEN EXPR ENV CONTEXT LOCATION)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (ACCUM-TYPE-OF A &OPTIONAL (B A))  types/hierarchy.lisp [See above]
- - (%CAST-NODE NODE TO-TYPE LOCATION)  analysis/ops.lisp [See above]
- - (%WIDEN-NODE NODE ACCUM LOCATION)  analysis/ops.lisp [See above]

- (ANALYZE-WITH-PRECISION-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (ANALYZE-WITH-WARP-SPECIALIZATION-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%LOWER-WARP-SPECIALIZATION EXPR LOCATION &KEY (GATED T))  analysis/control.lisp [See above]

- (ANALYZE-WORKGROUP-STRIDE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/control.lisp
- - (%WORKGROUP-STRIDE-PARSE EXPR)  analysis/control.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%TS-CANONICALIZE-TENSOR-TYPE RAW-TYPE)  analysis/control.lisp [See above]
- - (%EXPAND-WORKGROUP-STRIDE-FORM EXPR LOCATION)  analysis/control.lisp [See above]

- (ANF-TRANSFORM EXPR)  anf-transform.lisp
- - (%ANF-TRANSFORM EXPR)  anf-transform.lisp
- - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp
- - - - (ANF-IS-ATOMIC? EXPR)  anf-transform.lisp
- - - - (%INDEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp [See above]
- - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - (%INDEPENDENT-REDUCTION-SPLIT-FOR-AD FORM)  analysis/ops.lisp
- - - - - (%INDEPENDENT-REDUCTION-EXPAND FORM)  analysis/ops.lisp [See above]
- - - - (%DEPENDENT-REDUCTION-FORM-P FORM)  analysis/ops.lisp [See above]
- - - - (%DEPENDENT-REDUCTION-VJP FORM)  analysis/ops.lisp [See above]
- - - - (%REFUSE-DEPENDENT-AUTODIFF FORM)  analysis/ops.lisp [See above]
- - - - (%ANF-BIND-IF-NESTED FORM BINDINGS IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp
- - - - (%ANF-NORMALIZE-SET! EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE-PLACE PLACE)  anf-transform.lisp
- - - - - - (ANF-NORMALIZE-ARGS ARGS)  anf-transform.lisp
- - - - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - - - (ANF-NORMALIZE-ARGS ARGS)  anf-transform.lisp [RECURSION]
- - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-IF OP EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - (%ANF-TRANSFORM EXPR)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-IF+ OP EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (%ANF-TRANSFORM EXPR)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-COND EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (%ANF-TRANSFORM EXPR)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-LET EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (ANF-NORMALIZE-ARGS ARGS)  anf-transform.lisp [See above]
- - - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-DOTIMES OP EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-WHILE OP EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE EXPR IS-NESTED?)  anf-transform.lisp [RECURSION]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - - (%ANF-NORMALIZE-ATOMIC OP EXPR IS-NESTED?)  anf-transform.lisp
- - - - - (ANF-NORMALIZE-PLACE PLACE)  anf-transform.lisp [See above]
- - - - - (ANF-NORMALIZE-ARGS ARGS)  anf-transform.lisp [See above]
- - - - - (ANF-FRESH-TEMP)  anf-transform.lisp [See above]
- - - (%STRIP-CTX-DECLARES EXPR)  anf-transform.lisp
- - (%ALPHA-RENAME-SHADOWED-LETS FORM &OPTIONAL ENV BOUND)  anf-transform.lisp
- - - (%ALPHA-RENAME-SHADOWED-LETS FORM &OPTIONAL ENV BOUND)  anf-transform.lisp [RECURSION]
- - - (%RENAMABLE-VAR-P SYM)  anf-transform.lisp
- - - (%FORM-MENTIONS-SYMBOL-P FORM SYM)  analysis/control.lisp [See above]
- - - (%FRESH-SHADOW-NAME SYM)  anf-transform.lisp
- - - (%DOTIMES-FAMILY-HEAD-P HEAD)  anf-transform.lisp [See above]
- - (%NARY-NORMALIZE FORM)  anf-transform.lisp
- - - (%NARY-NORMALIZE FORM)  anf-transform.lisp [RECURSION]
- - - (%NARY-FOLD-LEFT EXPR)  analysis/ops.lisp [See above]
- - - (%NARY-CHAIN-COMPARISON EXPR)  analysis/ops.lisp
- - (%238-STRIP-C-T-FORMS FORM)  analysis/compile-time.lisp
- - - (%238-C-T-FORM-P FORM)  analysis/compile-time.lisp
- - - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]
- - - (%CT-HEAD FORM)  analysis/compile-time.lisp [See above]

- (ANF-TRANSFORM-MODULE FORMS)  anf-transform.lisp
- - (WITH-TEMPLATE-TYPE PARAMS &BODY BODY)  templates.lisp
- - - (%168-TEMPLATABLE-BODY BODY)  templates.lisp
- - - - (%168-HEAD-NAME FORM)  templates.lisp
- - - - (%168-GRID-FUNCTION-AS-DEF-FUNCTION FORM)  templates.lisp
- - - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]
- - - (%168-MARK-GRID-FUNCTIONS GRID-NAMES EXPANSION)  templates.lisp

- (AWAIT BARRIER)  macros.lisp

- (C-T-ASSERT &WHOLE FORM TEST &REST MESSAGE-PARTS)  macros.lisp
- - (%C-T-FORM FORM)  analysis/compile-time.lisp
- - - (%CT-RUN FORM ENV LOCATION &OPTIONAL TOPLEVEL-P)  analysis/compile-time.lisp [See above]

- (C-T-OUTPUT &WHOLE FORM &REST ARGS)  macros.lisp
- - (%C-T-FORM FORM)  analysis/compile-time.lisp [See above]

- (COMPILE-CRISP-FORM-TO-IR-STRING CRISP-FORM &KEY (DEBUG-P NIL))  analysis/core.lisp
- - (GENERATE-LOCATION-MAP FORMS)  analysis/core.lisp [See above]
- - (GENERATE-LLVM-IR SEMANTIC-FUNCTION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  codegen.lisp [See above]

- (CREATE-NUMERIC-HIERARCHY TYPE-NAMES)  types/hierarchy.lisp

- (DEF-BINARY-MATH-ANALYZER NAME NODE-CONSTRUCTOR OP-STRING)  analysis/ops.lisp
- - (%REQUIRE-ARITY EXPR WANT OP-STRING LOCATION)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (DEF-BINARY-MATH-CODEGEN NODE-TYPE INTRINSIC-NAME &OPTIONAL NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE)  codegen.lisp
- - (GENERATE-NODE-IR (NODE SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%224-CRISP-TYPE-BY-NAME NAME)  codegen.lisp
- - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - (%MATH-CALL-NAME INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE ARITY SIZE)  codegen.lisp [See above]
- - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - (%ATTACH-DEBUG-LOC INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp [See above]

- (DEF-BINARY-OP-ANALYZER NAME NODE-CONSTRUCTOR OP-STRING)  analysis/ops.lisp
- - (%NARY-ARITH-PROLOGUE EXPR OP-STRING LOCATION)  analysis/ops.lisp
- - - (%NARY-FOLD-LEFT EXPR)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (%CHECK-QINT-ARITH OP LEFT-TYPE RIGHT-TYPE LOCATION)  analysis/ops.lisp
- - - (%MF-FORMAT-TYPE-P TYPE)  macros.lisp [See above]
- - - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - (GET-PROMOTED-TYPE TYPE-A-NAME TYPE-B-NAME)  type-checker.lisp [See above]

- (DEF-BINARY-OP-CODEGEN NODE-TYPE INT-INST FLOAT-INST ACCESSOR-PREFIX)  codegen.lisp
- - (GENERATE-NODE-IR (NODE SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (BUILD-CAST-IF-NEEDED BUILDER MODULE FROM-VAL FROM-TYPE-NAME TO-TYPE-NAME)  codegen.lisp [See above]
- - (%ARITH-CATEGORY TYPE-NAME)  codegen.lisp [See above]
- - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - (%ATTACH-DEBUG-LOC INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp [See above]

- (DEF-CAST-CODEGEN NODE-TYPE DOCSTRING ARG-ACCESSOR TYPE-ACCESSOR &BODY BODY)  codegen.lisp
- - (GENERATE-NODE-IR (NODE SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]

- (DEF-COMPARISON-ANALYZER NAME NODE-CONSTRUCTOR OP-STRING)  analysis/ops.lisp
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (%NARY-CHAIN-COMPARISON EXPR)  analysis/ops.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (GET-PROMOTED-TYPE TYPE-A-NAME TYPE-B-NAME)  type-checker.lisp [See above]
- - (CREATE-IMPLICIT-CAST NODE TARGET-TYPE LOCATION)  analysis/ops.lisp [See above]

- (DEF-COMPARISON-CODEGEN TYPE-NAME INT-PRED FLOAT-PRED ACCESSOR-PREFIX)  codegen.lisp
- - (GENERATE-NODE-IR (NODE SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]
- - (EXTRACT-PRIMARY-VALUE BUILDER VALUE TYPE-SPEC)  codegen/abi.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]

- (DEF-CONSTRAINT &WHOLE FORM &REST PARTS)  macros.lisp
- - (%240-DEFINE-CT-FUNCTION FORM)  analysis/compile-time.lisp [See above]

- (DEF-ENUMERATION NAME &REST SPECS)  enums.lisp

- (DEF-FOREIGN-FUNCTION C-NAME SIGNATURE &OPTIONAL BACKWARD-NAME)  macros.lisp
- - (REGISTER-FOREIGN-FUNCTION C-NAME SIGNATURE &OPTIONAL BACKWARD-NAME)  compiler.lisp
- - - (ANALYZE-RETURN-TYPE-FROM-SPEC FN-SPEC)  environment.lisp [See above]
- - - (PARSE-TYPE-SPECIFIER SPEC)  environment.lisp [See above]
- - - (%FOREIGN-C-NAME SYM)  macros.lisp
- - - (%REGISTER-FOREIGN-BACKWARD C-NAME PARAMS RETURN-TYPES BACKWARD-NAME)  compiler.lisp
- - - - (%FFI-ACTIVE-SCALAR-PARAM-P TYPE-SPEC)  compiler.lisp
- - - - - (%CRISP-FLOAT-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - - (%CRISP-INTEGER-SCALAR-TYPE-P TYPE-SPEC)  autodiff.lisp [See above]
- - - - (%FFI-POINTER-PARAM-P TYPE-SPEC)  compiler.lisp
- - - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]

- (DEF-GRID-FUNCTION NAME PARAMS &REST BODY)  macros.lisp
- - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]

- (DEF-HARDWARE-PROFILE NAME &REST PROPLIST)  macros.lisp
- - (REGISTER-HARDWARE-PROFILE NAME PROPLIST)  hardware-profile.lisp [See above]

- (DEF-KERNEL NAME PARAMS &REST BODY)  macros.lisp
- - (PARSE-KERNEL-SIGNATURE NAME PARAMS BODY)  macros.lisp
- - - (%240-RESOLVE-KERNEL-DECLARES BODY)  analysis/compile-time.lisp
- - - - (%240-RESOLVE-CALLS SPEC)  analysis/compile-time.lisp [See above]
- - - (%PARSE-KERNEL-TYPE-DECLARATIONS PARAMS DECLARATIONS)  macros.lisp
- - - - (STRICT-VALID-TYPE-P SPEC)  macros.lisp [See above]
- - - - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - (%VALIDATE-KERNEL-PARAMETERS PARAMS TYPE-MAP NAME)  macros.lisp
- - - - (%224-INSTANTIATE-SIGNATURE-STRUCTS FORM)  environment.lisp [See above]
- - - - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]
- - - - (%STORAGE-HANDLE-NESTED-ELEMENT TYPE-SPEC)  macros.lisp
- - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - - (%ALIAS-RESOLVED-STORAGE-HANDLE-P TYPE-SPEC)  macros.lisp
- - - - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - - (%STORAGE-HANDLE-INCOMPLETE-ELEMENT TYPE-SPEC)  macros.lisp [See above]
- - - - (%INCOMPLETE-STORAGE-HANDLE-P TYPE-SPEC)  macros.lisp
- - - - - (%RESOLVE-ALIAS-STRICT SPEC)  macros.lisp
- - - - - - (%RESOLVE-ALIAS-STRICT-CHECKED SPEC SEEN)  macros.lisp
- - - - - - - (%RESOLVE-ALIAS-STRICT-CHECKED SPEC SEEN)  macros.lisp [RECURSION]
- - - - - (%STORAGE-HANDLE-TYPE-P TYPE-SPEC)  macros.lisp [See above]
- - - - - (EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - (INCOMPLETE-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]
- - - - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - - - (%USER-RECORD-TYPE-P TYPE-SPEC)  metadata-val.lisp [See above]
- - - (%EXPLODE-KERNEL-ARGS PARAMS SIGNATURE)  macros.lisp [See above]
- - - (%CHECK-DIFFERENTIATE-KERNEL-SIGNATURE NAME SIGNATURE-TYPES DECLARATIONS)  macros.lisp
- - (DEF-KERNEL-EXACT NAME PARAMS &REST BODY)  macros.lisp [See above]

- (DEF-MICROFLOAT-BLOCK NAME &KEY BASE SCALE ACCUM SHAPE) :CRISP-LANGUAGE  macros.lisp
- - (REGISTER-MICROFLOAT-BLOCK NAME BASE SCALE ACCUM &OPTIONAL SHAPE)  macros.lisp
- - (%MF-FAKE-QUANT-FORM NM N X Y)  macros.lisp
- - (%MF-DECODE-BODY FMT)  macros.lisp
- - (%MF-ENCODE-BODY FMT OP DECODE-NAME)  macros.lisp
- - - (%MF-FP8-ENCODE-BODY OP FIRST-THRESHOLD STEPS MANTISSA-BITS SHIFT-UP DENORM-SCALE SIGN-BIT TOP-CODE MAX-TEXT EXTRA-CLAUSE NAN-CODE)  macros.lisp

- (DEF-QINT NAME &KEY BASE ACCUM) :CRISP-LANGUAGE  macros.lisp
- - (DEF-DERIVED-TYPE NEW-NAME ORIGINAL-TYPE &KEY (SUBST NIL SUBST-P))  macros.lisp
- - - (COMPUTE-BASE-TYPE ORIGINAL-TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (REGISTER-DERIVED-TYPE NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)  types/hierarchy.lisp [See above]
- - (SET-ACCUM OPERANDS ACCUM) :CRISP-LANGUAGE  macros.lisp
- - - (REGISTER-ACCUM-TYPE OPERANDS ACCUM)  types/hierarchy.lisp
- - - - (%ACCUM-KEY A B)  types/hierarchy.lisp [See above]
- - - - (%VALIDATE-ACCUM-PAIR A B ACCUM)  types/hierarchy.lisp
- - - - - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - (REGISTER-QINT NAME ACCUM)  types/hierarchy.lisp
- - - (%QINT-CHECK-INTEGER TYPE-NAME)  types/hierarchy.lisp
- - - - (%ACCUM-NUMERIC-PARTS TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (%QINT-SET-ROLE TYPE-NAME ROLE)  types/hierarchy.lisp
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (%REGISTER-TO-QINT NAME)  types/hierarchy.lisp

- (DEF-QINT-PRODUCT NAME OPERANDS &KEY ACCUM) :CRISP-LANGUAGE  macros.lisp
- - (DEF-DERIVED-TYPE NEW-NAME ORIGINAL-TYPE &KEY (SUBST NIL SUBST-P))  macros.lisp [See above]
- - (SET-ACCUM OPERANDS ACCUM) :CRISP-LANGUAGE  macros.lisp [See above]
- - (REGISTER-QINT-PRODUCT NAME OPERANDS)  types/hierarchy.lisp
- - - (QINT-ROLE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (%QINT-SET-ROLE TYPE-NAME ROLE)  types/hierarchy.lisp [See above]

- (DEF-RECORD NAME &REST MEMBERS)  macros.lisp
- - (BRAND &REST ARGS)  macros.lisp [See above]
- - (REGISTER-BRAND-DEFINITION STRUCT-NAME BRAND-FORM)  types/brand.lisp [See above]
- - (REGISTER-STRUCT-DEFINITION NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))  structs.lisp [See above]
- - (VALIDATE-AND-REORDER-STRUCT-ARGS STRUCT-NAME DEFINED-MEMBERS ARGS)  structs.lisp [See above]

- (DEF-SETTER NAME ARGS &BODY BODY)  macros.lisp
- - (DEF-FUNCTION NAME PARAMS &REST BODY-AND-LOCATION)  macros.lisp [See above]

- (DEF-TYPE NAME TYPE-SPEC)  macros.lisp
- - (%RESOLVE-HANDLE-ELEMENT-ACCESSOR SPEC)  macros.lisp
- - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - (RESOLVE-TYPE-ACCESSOR SPEC)  types/hierarchy.lisp [See above]
- - - (%TYPE-ACCESSOR-FORM-P SPEC)  types/hierarchy.lisp [See above]
- - (VALID-TYPE-P TYPE-SPEC)  types/validation.lisp [See above]

- (DEF-TYPE-FUNCTION &WHOLE FORM &REST PARTS)  macros.lisp
- - (%240-DEFINE-CT-FUNCTION FORM)  analysis/compile-time.lisp [See above]

- (DEF-UNARY-MATH-ANALYZER NAME NODE-CONSTRUCTOR OP-STRING)  analysis/ops.lisp
- - (%REQUIRE-ARITY EXPR WANT OP-STRING LOCATION)  analysis/ops.lisp [See above]
- - (ANALYZE-EXPRESSION EXPR ENV CONTEXT LOCATION)  analysis/core.lisp [See above]
- - (GET-SINGLE-VALUE-TYPE NODE)  analysis/core.lisp [See above]

- (DEF-UNARY-MATH-CODEGEN NODE-TYPE INTRINSIC-NAME &OPTIONAL NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE)  codegen.lisp
- - (GENERATE-NODE-IR (NODE SEMANTIC-HW-OP) BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)  mma.lisp [See above]
- - (SEMANTIC-NODE-TYPE NODE)  analysis/core.lisp [See above]
- - (%224-CRISP-TYPE-BY-NAME NAME)  codegen.lisp [See above]
- - (CRISP-TYPE-TO-LLVM-TYPE TYPE-SPEC MODULE)  codegen/abi.lisp [See above]
- - (%MATH-CALL-NAME INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE ARITY SIZE)  codegen.lisp [See above]
- - (%APPLY-PRECISION-FMF INST)  codegen.lisp [See above]
- - (%ATTACH-DEBUG-LOC INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)  codegen.lisp [See above]

- (DEFINE-FORWARD-ONLY-VALIDATOR NAME ARGS &BODY BODY)  metadata-val.lisp

- (DUMP-ENV ENV &KEY (TITLE Environment Dump)) :CRISP.UTILS  utils.lisp

- (GET-TEMPLATE-SIGNATURE NAME CONCRETE-TYPES)  templates.lisp

- (GRID-REDUCE! &WHOLE FORM &REST ARGS)  analysis/ops.lisp
- - (%GRID-REDUCE!-EXPAND FORM)  analysis/ops.lisp
- - - (%REDUCTION-CALL-SHAPE FORM)  analysis/ops.lisp [See above]
- - - (%FUSED-GRID-REDUCE-FORM FORM)  analysis/ops.lisp
- - - - (%INDEPENDENT-REDUCTION-EXPAND FORM)  analysis/ops.lisp [See above]
- - - - (%FUSED-GRID-REDUCE-CHECK-KEYS STRATEGY REST CLAUSES)  analysis/ops.lisp
- - - - - (%GRID-REDUCE-REFUSE FMT &REST ARGS)  analysis/ops.lisp
- - - - (%FUSED-GRID-REDUCE-ATOMIC-FORM STRATEGY CLAUSES RWG)  analysis/ops.lisp
- - - - - (%GRID-ATOMIC-OP-NAME FN)  analysis/ops.lisp [See above]
- - - - - (%GRID-REDUCE-REFUSE FMT &REST ARGS)  analysis/ops.lisp [See above]
- - - - - (%NOTE-REDUCTION-LAUNCH-INIT OP RETURN-CELL IDENTITY)  analysis/ops.lisp [See above]
- - - - - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - - - - (COMPILER-NO-OP)  macros.lisp [See above]
- - - - (%FUSED-GRID-REDUCE-LAST-MAN-FORM CLAUSES REST RWG)  analysis/ops.lisp
- - - - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [See above]
- - - - - (%GRID-REDUCE-REFUSE FMT &REST ARGS)  analysis/ops.lisp [See above]
- - - - - (%IMPLICIT-SCRATCH-BINDING-NAME VAR KEY)  analysis/ops.lisp [See above]
- - - - - (%IMPLICIT-SCRATCH-ALLOC-FORM KEY ELEM-TYPE)  analysis/ops.lisp [See above]
- - - - - (%CLAUSE-KEY CLAUSE MIN-LEN KEY)  analysis/ops.lisp [See above]
- - - - - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - - - - (COMPILER-NO-OP)  macros.lisp [See above]
- - - (%FUSED-GRID-REDUCE-DEPENDENT-FORM FORM)  analysis/ops.lisp
- - - - (%DEPENDENT-REDUCTION-VALIDATE FORM)  analysis/ops.lisp [See above]
- - - - (%IDENTITY-SCAN-TYPE FORM)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-BINDING-NAME VAR KEY)  analysis/ops.lisp [See above]
- - - - (%IMPLICIT-SCRATCH-ALLOC-FORM KEY ELEM-TYPE)  analysis/ops.lisp [See above]
- - - - (%CLAUSE-KEY CLAUSE MIN-LEN KEY)  analysis/ops.lisp [See above]
- - - - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - - - (COMPILER-NO-OP)  macros.lisp [See above]

- (INITIALIZE-TEMPLATES)  templates.lisp

- (IS-ADDRESS-SPACE? X)  enums.lisp

- (IS-LOGGING?)  macros.lisp

- (IS-RUNTIME-CHECKING?)  macros.lisp

- (LOAD-TILE SRC TILE GRID-LIST &REST KEY-ARGS)  macros.lisp

- (LOOK-BACK-SCAN VALUE TILE)  macros.lisp

- (MAKE-ARRIVAL-SYNC COUNT)  macros.lisp

- (MAKE-ASYNC-BARRIER &KEY MODE)  macros.lisp

- (MAKE-SCRATCH-MATRIX-RING ELEM DIMS &REST KEY-ARGS)  macros.lisp
- - (%RING-COUNT-FROM-KEYS OP KEY-ARGS)  macros.lisp

- (MAKE-SCRATCH-SOA-VECTOR STRUCT-TYPE N &KEY (ADDRESS-SPACE LOCAL))  macros.lisp
- - (%FOLD-SCRATCH-SIZE-EXPR X)  analysis/structs.lisp [See above]
- - (%CHECK-SOA-VECTOR-ELEMENT ELEMENT-TYPE SPEC)  types/validation.lisp [See above]
- - (%SOA-FIELD-LAYOUT STRUCT-NAME PITCH)  structs.lisp
- - - (%SOA-LAYOUT-PLAN STRUCT-NAME)  structs.lisp [See above]
- - - (CALCULATE-NATIVE-PADDING CURRENT-OFFSET ALIGNMENT)  structs.lisp [See above]

- (MAKE-SCRATCH-TENSOR-RING ELEM DIMS &REST KEY-ARGS)  macros.lisp
- - (%RING-COUNT-FROM-KEYS OP KEY-ARGS)  macros.lisp [See above]

- (MAKE-SCRATCH-VECTOR-RING ELEM DIM &REST KEY-ARGS)  macros.lisp
- - (%RING-COUNT-FROM-KEYS OP KEY-ARGS)  macros.lisp [See above]

- (MAKE-STRUCTURE-TEMPLATE-INSTANCE TEMPLATE-NAME CONCRETE-TYPES &REST CTOR-ARGS)  templates.lisp
- - (MANGLE-TEMPLATE-STRUCT-NAME NAME PARAMS)  mangling.lisp [See above]
- - (ENSURE-TEMPLATE-INSTANTIATION NAME EXPLICIT-ARG-TYPES COMPILER-CALLBACK)  templates.lisp [See above]
- - (COMPILE-TOPLEVEL-FORM FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)  analysis/core.lisp [See above]

- (MANGLE-FUNCTION-VARIANT-NAME BASE-NAME PARAM-TYPES)  mangling.lisp

- (MANGLE-TYPE-SPEC TYPE-SPEC)  mangling.lisp

- (MARSHALL-MATRIX TYPE-ALIAS BYTE-SIZE PTR OFF_0 OFF_1 STR_0 STR_1 EXT_0 EXT_1 LENGTH)  macros.lisp
- - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp [See above]

- (MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST KWARGS)  macros.lisp
- - (%REFUSE-INCOMPLETE-MARSHALL-TARGET MACRO-NAME TYPE-ALIAS)  macros.lisp [See above]
- - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp [See above]

- (MARSHALL-VECTOR TYPE-ALIAS BYTE-SIZE PTR OFF_0 STR_0 EXT_0 LENGTH)  macros.lisp
- - (CANONICALIZE-TYPE-SPECIFIER SPEC)  types/validation.lisp [See above]
- - (%MARSHALL-TENSOR TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)  macros.lisp [See above]

- (PARSE-STRUCT-MEMBER-SPEC SPEC)  structs.lisp
- - (%240-RESOLVE-MEMBER MEMBER)  analysis/compile-time.lisp
- - - (%240-MENTIONS-CALL-P SPEC)  analysis/compile-time.lisp
- - - - (%240-CALL-FORM-P SPEC)  analysis/compile-time.lisp [See above]
- - - (%RESOLVE-HANDLE-ELEMENT-ACCESSOR SPEC)  macros.lisp [See above]

- (PARSE-TEMPLATE-PARAMETER-SPEC PARAM)  types/validation.lisp

- (POSITION-TILE TILE PARENT GRID-LIST)  macros.lisp

- (POSITION-TILE-AT TILE PARENT GRID-LIST)  macros.lisp

- (PRINT-OBJECT (OBJ PARAMETER-DEF) STREAM) :COMMON-LISP  parameters.lisp

- (R-T-OUTPUT-0 &REST ARGS)  macros.lisp
- - (WHEN-THREAD-IS IDS &BODY BODY)  macros.lisp [See above]
- - (R-T-OUTPUT &REST ARGS)  macros.lisp

- (REDUCE-VEC &WHOLE FORM &REST ARGS)  analysis/ops.lisp
- - (%REDUCE-VEC-EXPAND FORM)  analysis/ops.lisp [See above]

- (REGISTER-OVERLOAD ALIAS REAL-NAME)  environment.lisp

- (REGISTER-VJP NAME FN)  autodiff.lisp

- (REORDER-TEMPLATE-ARGS-FROM-KEYWORDS ARGS PARAM-NAMES)  templates.lisp

- (SET-DERIVED ANCESTOR-TYPE DESCENDANT-TYPE)  macros.lisp
- - (REGISTER-SET-DERIVED ANCESTOR-TYPE-NAME DESCENDANT-TYPE-NAME)  types/hierarchy.lisp
- - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - (VALIDATE-SET-DERIVED-SHAPE ANCESTOR-STRUCT DESCENDANT-STRUCT ANCESTOR-NAME DESCENDANT-NAME)  types/hierarchy.lisp
- - - - (FLATTEN-STRUCT-DATA-MEMBERS STRUCT-DEF)  types/hierarchy.lisp
- - - - - (GET-NATIVE-SIZE TYPE-SPEC)  structs.lisp [See above]
- - - - - (GET-TYPE-BASE TYPE-NAME)  types/hierarchy.lisp [See above]
- - - - - (FLATTEN-STRUCT-DATA-MEMBERS STRUCT-DEF)  types/hierarchy.lisp [RECURSION]
- - - - (RESOLVE-TYPE-ALIAS TYPE-SPEC)  types/validation.lisp [See above]
- - - (IS-SUBSTITUTABLE-FOR? SOURCE-TYPE TARGET-TYPE)  types/hierarchy.lisp [See above]

- (STORE-TILE TILE DEST GRID-LIST &REST KEY-ARGS)  macros.lisp

- (TEMPLATE-INSTANTIATION FORM)  templates.lisp

- (VALIDATE-01-ALIASES METADATA-PATH)  metadata.lisp
- - (VALIDATE-METADATA-DEF-TYPE METADATA-PATH TYPE-NAME TARGET-TYPE)  metadata.lisp

- (VALIDATE-04-BASIC-STRUCT METADATA-PATH)  metadata.lisp
- - (VALIDATE-STRUCT-PRESENCE METADATA-PATH EXPECTED-STRUCTS &KEY (UNEXPECTED-STRUCTS
                                                                   NIL))  metadata.lisp

- (VALIDATE-06-NESTED-STRUCTS METADATA-PATH)  metadata.lisp
- - (VALIDATE-STRUCT-PRESENCE METADATA-PATH EXPECTED-STRUCTS &KEY (UNEXPECTED-STRUCTS
                                                                   NIL))  metadata.lisp [See above]

- (VALIDATE-071-01-COMPACT-VECTOR-GET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp
- - (%072-HAS-OFFSET-LOAD BODY)  metadata-val.lisp

- (VALIDATE-071-02-COMPACT-VECTOR-SET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]
- - (%072-HAS-OFFSET-LOAD BODY)  metadata-val.lisp [See above]

- (VALIDATE-071-03-COMPACT-MATRIX-GET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]

- (VALIDATE-071-05-STRIDED-VECTOR-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]

- (VALIDATE-072-01-COMPACT-OFFSET-VECTOR-GET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]
- - (%072-HAS-OFFSET-LOAD BODY)  metadata-val.lisp [See above]

- (VALIDATE-072-02-COMPACT-OFFSET-VECTOR-SET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]
- - (%072-HAS-OFFSET-LOAD BODY)  metadata-val.lisp [See above]

- (VALIDATE-072-04-COMPACT-NO-OFFSET-IR IR-PATH)  metadata-val.lisp
- - (%071-KERNEL-BODY IR FUNCTION-NAME)  metadata-val.lisp [See above]
- - (%071-HAS-STRIDE-MUL BODY)  metadata-val.lisp [See above]
- - (%072-HAS-OFFSET-LOAD BODY)  metadata-val.lisp [See above]

- (VALIDATE-074-02-SCRATCH-VECTOR-PROPAGATION-IR IR-PATH)  metadata-val.lisp
- - (%074-COUNT-KERNEL-PARAMS IR KERNEL-NAME)  metadata-val.lisp

- (VALIDATE-074-03-SCRATCH-TENSOR-PROPAGATION-IR IR-PATH)  metadata-val.lisp
- - (%074-COUNT-KERNEL-PARAMS IR KERNEL-NAME)  metadata-val.lisp [See above]

- (VALIDATE-074-04-SCRATCH-MATRIX-PROPAGATION-IR IR-PATH)  metadata-val.lisp
- - (%074-COUNT-KERNEL-PARAMS IR KERNEL-NAME)  metadata-val.lisp [See above]

- (VALIDATE-075-01-SCRATCH-VECTOR-IMPLICIT-META META-PATH)  metadata-val.lisp
- - (%075-FIND-KERNEL METACRISP-PATH KERNEL-NAME)  metadata-val.lisp
- - (%075-VALIDATE-TENSOR-IMPLICIT TAG K-DEF EXPECTED-TYPE-HEAD EXPECTED-N EXPECTED-SLOTS EXPECTED-ADDR-SPACE EXPECTED-SIZE-EXPR)  metadata-val.lisp

- (VALIDATE-075-02-SCRATCH-TENSOR-N3-IMPLICIT-META META-PATH)  metadata-val.lisp
- - (%075-FIND-KERNEL METACRISP-PATH KERNEL-NAME)  metadata-val.lisp [See above]
- - (%075-VALIDATE-TENSOR-IMPLICIT TAG K-DEF EXPECTED-TYPE-HEAD EXPECTED-N EXPECTED-SLOTS EXPECTED-ADDR-SPACE EXPECTED-SIZE-EXPR)  metadata-val.lisp [See above]

- (VALIDATE-075-03-SCRATCH-MATRIX-IMPLICIT-META META-PATH)  metadata-val.lisp
- - (%075-FIND-KERNEL METACRISP-PATH KERNEL-NAME)  metadata-val.lisp [See above]
- - (%075-VALIDATE-TENSOR-IMPLICIT TAG K-DEF EXPECTED-TYPE-HEAD EXPECTED-N EXPECTED-SLOTS EXPECTED-ADDR-SPACE EXPECTED-SIZE-EXPR)  metadata-val.lisp [See above]

- (VALIDATE-10-BASICS-META PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-METADATA METADATA-PATH KERNEL-NAME &KEY (TARGETS NIL
                                                              TARGETS-P))  metadata-val.lisp

- (VALIDATE-10-BASICS-MULTI PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-METADATA METADATA-PATH KERNEL-NAME &KEY (TARGETS NIL
                                                              TARGETS-P))  metadata-val.lisp [See above]

- (VALIDATE-10-BASICS-SPV PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-METADATA METADATA-PATH KERNEL-NAME &KEY (TARGETS NIL
                                                              TARGETS-P))  metadata-val.lisp [See above]

- (VALIDATE-12-MULTIPLE-KERNELS PATHS)  metadata-val.lisp
- - (VALIDATE-KERNEL-METADATA METADATA-PATH KERNEL-NAME &KEY (TARGETS NIL
                                                              TARGETS-P))  metadata-val.lisp [See above]

- (VALIDATE-14-PHYSICAL-SIGNATURE PATHS)  metadata.lisp

- (VALIDATE-220-HANDLE-TYPES-RESOLVABLE METADATA-PATH)  metadata-val.lisp

- (VALIDATE-222-SOA-PARAM-METADATA METADATA-PATH)  metadata-val.lisp

- (VALIDATE-ADDITION-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp

- (VALIDATE-ANCESTOR-DISTANCE IR-PATH)  metadata-val.lisp
- - (%EXTRACT-FN-BODY-FROM-IR IR-CONTENT FN-DEFINE-PREFIX)  metadata-val.lisp
- - (COUNT-SUBSTRING NEEDLE HAYSTACK)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-ADD IR-PATH)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-FADD IR-PATH)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-MAX IR-PATH)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-MIN IR-PATH)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-SUB IR-PATH)  metadata-val.lisp

- (VALIDATE-ATOMICRMW-XCHG IR-PATH)  metadata-val.lisp

- (VALIDATE-BASIC-GRAD-SIGNATURE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-C-STYLE-NAME-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp

- (VALIDATE-CALL-FUNCTION-F-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp [See above]

- (VALIDATE-CALL-FUNCTION-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp [See above]

- (VALIDATE-CELL-ADD-F-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp [See above]

- (VALIDATE-CELL-ADD-I-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp [See above]

- (VALIDATE-DEF-RECORD-EXPLODE-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-DEF-RECORD-EXPLOSION METADATA-PATH)  metadata-val.lisp

- (VALIDATE-DEF-RECORD-EXPLOSION-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-DERIVED-ACCESSORS IR-PATH)  metadata-val.lisp

- (VALIDATE-DESCENDANT-DISTANCE IR-PATH)  metadata-val.lisp
- - (%EXTRACT-FN-BODY-FROM-IR IR-CONTENT FN-DEFINE-PREFIX)  metadata-val.lisp [See above]
- - (COUNT-SUBSTRING NEEDLE HAYSTACK)  metadata-val.lisp [See above]

- (VALIDATE-DIVISION-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-FLOAT-LITERALS-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-INTEGER-LITERALS-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-MAT-BASIC-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-MATRIX-ADD-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-MULTIPLE-SCRATCH-CELLS METADATA-PATH)  metadata-val.lisp

- (VALIDATE-MULTIPLY-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-MULTIPLY-GRAD-METADATA PATHS)  metadata-val.lisp

- (VALIDATE-MY-KERNEL-SCRATCH-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-NESTED-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-NO-SROA-GRAD-LEAK METADATA-PATH)  metadata-val.lisp
- - (%READ-METACRISP-FORMS PATH)  metadata-val.lisp
- - (%METACRISP-SECTION FORMS KEY)  metadata-val.lisp [See above]
- - (%ENDS-WITH-GRAD-P NAME)  metadata-val.lisp
- - (%STRIP-GRAD-SUFFIX NAME)  metadata-val.lisp
- - (%FIND-DECL-ENTRY DECL-SIG NAME)  metadata-val.lisp

- (VALIDATE-NO-SUBST-OVERLOADS IR-PATH)  metadata-val.lisp

- (VALIDATE-POINT-IN-METADATA METADATA-PATH)  metadata-val.lisp

- (VALIDATE-PTX-HAS-NOUNROLL-PRAGMA FILE PTX-TEXT)  mma.lisp

- (VALIDATE-PTX-MINNCTAPERSM-2 FILE PTX-TEXT)  mma.lisp
- - (%VALIDATE-PTX-MINNCTAPERSM PTX-TEXT EXPECTED)  mma.lisp
- - - (%PTX-MINNCTAPERSM PTX-TEXT)  mma.lisp

- (VALIDATE-PTX-MINNCTAPERSM-4 FILE PTX-TEXT)  mma.lisp
- - (%VALIDATE-PTX-MINNCTAPERSM PTX-TEXT EXPECTED)  mma.lisp [See above]

- (VALIDATE-PTX-NO-MINNCTAPERSM FILE PTX-TEXT)  mma.lisp

- (VALIDATE-REC-KB-BASIC IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-REC-KB-CT-PROP IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-REC-KB-NON-OVERLOADABLE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-REC-KB-NOT-FLOAT IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-REC-KB-UNUSED-FIELD IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-RECORD-GRAD-METADATA PATHS)  metadata-val.lisp

- (VALIDATE-RETURN-7-IR IR-PATH)  metadata-val.lisp
- - (VALIDATE-KERNEL-NAME-EXACT-IR IR-PATH EXPECTED-NAME)  metadata-val.lisp [See above]

- (VALIDATE-SCRATCH-CELL-EXPLOSION METADATA-PATH)  metadata-val.lisp

- (VALIDATE-SCRATCH-CELL-EXPLOSION-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-SPV-BF16-COOP SPV-PATH)  compiler.lisp
- - (%VALIDATE-COOP-OPERAND-ELEM SPV-PATH WANT-WIDTH LABEL &KEY REQUIRE-EXT INT-COMPONENTS)  codegen.lisp
- - - (RESOLVE-TOOL-EXECUTABLE TOOL-BASE)  compiler.lisp [See above]
- - - (%SPV-COOP-MATRICES TXT)  codegen.lisp
- - - - (%SPV-FLOAT-WIDTHS TXT)  mma.lisp
- - - - - (%SPV-LINES TXT)  mma.lisp
- - - - - - (%SPV-TOKENS S)  mma.lisp [See above]
- - - - (%SPV-INT-WIDTHS TXT)  codegen.lisp
- - - - - (%SPV-LINES TXT)  mma.lisp [See above]
- - - - (%SPV-INT-CONSTANTS TXT)  mma.lisp
- - - - - (%SPV-LINES TXT)  mma.lisp [See above]
- - - - (%SPV-LINES TXT)  mma.lisp [See above]
- - - (%SPV-USE-NAME USE)  mma.lisp

- (VALIDATE-SPV-CACHE-COOP-STREAMING SPV-PATH)  mma.lisp
- - (%SPV-CACHE-CONTROL-CENSUS SPV-PATH)  mma.lisp
- - - (%SPV-DISASM SPV-PATH)  mma.lisp
- - - - (RESOLVE-TOOL-EXECUTABLE TOOL-BASE)  compiler.lisp [See above]
- - - (%SPV-TOKENS S)  mma.lisp [See above]
- - (%SPV-DECO-IS DECO LEVEL CONTROL)  mma.lisp
- - (%SPV-CACHE-FAIL FMT &REST ARGS)  mma.lisp

- (VALIDATE-SPV-CACHE-STREAMING-LOADS SPV-PATH)  mma.lisp
- - (%SPV-CACHE-CONTROL-CENSUS SPV-PATH)  mma.lisp [See above]
- - (%SPV-CACHE-FAIL FMT &REST ARGS)  mma.lisp [See above]
- - (%SPV-DECO-IS DECO LEVEL CONTROL)  mma.lisp [See above]

- (VALIDATE-SPV-CACHE-STREAMING-STORES SPV-PATH)  mma.lisp
- - (%SPV-CACHE-CONTROL-CENSUS SPV-PATH)  mma.lisp [See above]
- - (%SPV-CACHE-FAIL FMT &REST ARGS)  mma.lisp [See above]
- - (%SPV-DECO-IS DECO LEVEL CONTROL)  mma.lisp [See above]

- (VALIDATE-SPV-FP16-COOP SPV-PATH)  mma.lisp
- - (%VALIDATE-COOP-OPERAND-ELEM SPV-PATH WANT-WIDTH LABEL &KEY REQUIRE-EXT INT-COMPONENTS)  codegen.lisp [See above]

- (VALIDATE-SPV-FUSED-BARRIER-UNCHANGED SPV-PATH)  mma.lisp
- - (%SPV-DISASM SPV-PATH)  mma.lisp [See above]

- (VALIDATE-SPV-PREFETCH-PARTITIONED SPV-PATH)  mma.lisp
- - (%SPV-DISASM SPV-PATH)  mma.lisp [See above]
- - (%VALIDATE-PREFETCH-SHAPE-LIST SHAPES EXPECTED-COUNT WHERE)  mma.lisp
- - (%SPV-PREFETCH-SHAPES TXT)  mma.lisp
- - - (%SPV-INT-CONSTANTS TXT)  mma.lisp [See above]
- - - (%SPV-LINES TXT)  mma.lisp [See above]

- (VALIDATE-SPV-PREFETCH-UNPARTITIONED SPV-PATH)  mma.lisp
- - (%SPV-DISASM SPV-PATH)  mma.lisp [See above]
- - (%VALIDATE-PREFETCH-SHAPE-LIST SHAPES EXPECTED-COUNT WHERE)  mma.lisp [See above]
- - (%SPV-PREFETCH-SHAPES TXT)  mma.lisp [See above]

- (VALIDATE-SPV-SPLIT-BARRIER SPV-PATH)  mma.lisp
- - (%SPV-DISASM SPV-PATH)  mma.lisp [See above]

- (VALIDATE-SPV-STREAM-DOUBLE-UNROLLED-X2 SPV-PATH)  mma.lisp
- - (%VALIDATE-SPV-STREAM-LOADS SPV-PATH WIDTH LO HI WHAT)  mma.lisp
- - - (%SPV-SCALAR-LOAD-COUNT SPV-PATH WIDTH)  mma.lisp
- - - - (%SPV-DISASM SPV-PATH)  mma.lisp [See above]
- - - - (%SPV-TOKENS S)  mma.lisp [See above]

- (VALIDATE-SPV-STREAM-NOT-UNROLLED SPV-PATH)  mma.lisp
- - (%VALIDATE-SPV-STREAM-LOADS SPV-PATH WIDTH LO HI WHAT)  mma.lisp [See above]

- (VALIDATE-SPV-STREAM-UNROLLED-X4 SPV-PATH)  mma.lisp
- - (%VALIDATE-SPV-STREAM-LOADS SPV-PATH WIDTH LO HI WHAT)  mma.lisp [See above]

- (VALIDATE-SPV-STREAM-UNROLLED-X8 SPV-PATH)  mma.lisp
- - (%VALIDATE-SPV-STREAM-LOADS SPV-PATH WIDTH LO HI WHAT)  mma.lisp [See above]

- (VALIDATE-SPV-TILE-ADDRESS-ARITH SPV-PATH)  mma.lisp
- - (RESOLVE-TOOL-EXECUTABLE TOOL-BASE)  compiler.lisp [See above]
- - (%SPV-I64-TYPE-IDS TXT)  mma.lisp
- - - (%SPV-LINES TXT)  mma.lisp [See above]
- - (%SPV-LINES TXT)  mma.lisp [See above]

- (VALIDATE-SUBTRACTION-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-TENSOR-AD-ATOMIC IR-PATH)  metadata-val.lisp

- (VALIDATE-TENSOR-ADD-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-TENSOR-BASIC-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-TOP-KERNEL-4-ARGS-IR IR-PATH)  metadata-val.lisp

- (VALIDATE-TRANSCENDENTAL-CHAIN-RULE IR-PATH)  metadata-val.lisp
- - (VALIDATE-GENERIC-GRAD-SIGNATURE IR-PATH FORWARD-NAME EXPECTED-COMMAS)  metadata-val.lisp [See above]

- (VALIDATE-VEC-ADD-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-BASIC-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-CHAIN-DEPTH-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-FAN-OUT-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-MIXED-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-MIXED-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-MULTIPLY-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-MVB-SUB-GRAD IR-PATH)  metadata-val.lisp

- (VALIDATE-VEC-TRANSCENDENTAL-GRAD IR-PATH)  metadata-val.lisp

- (WHEN-GROUP-IS IDS &BODY BODY)  macros.lisp
- - (%227-ELECTION-IDS FORM-NAME IDS BODY)  macros.lisp [See above]

- (WHEN-IS-LAST-WORKGROUP BINDINGS &BODY BODY)  macros.lisp
- - (%227-CHECK-LAST-WORKGROUP-BINDINGS BINDINGS)  macros.lisp
- - - (%227-FAIL CONTROL &REST ARGS)  macros.lisp [See above]
- - (WHEN-THREAD-IN-GROUP-IS IDS &BODY BODY)  macros.lisp [See above]
- - (COMPILER-NO-OP)  macros.lisp [See above]

- (WITH-STRUCT-ACCESSORS STRUCT-TYPE BINDINGS &BODY BODY)  macros.lisp


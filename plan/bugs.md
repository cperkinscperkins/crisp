
[x] 001 --debug/-g flag causes :debug log to be set. Incorrect. Those should be orthogonal.
[x] 002 function overloads are not resolving correctly. Seems to alwasy choose "last seen".
        tests/def-function-overloads.crisp demonstrates this problem.
[x] 003 %call_tmp = call <cannot get addrspace!> i32 <null operand!>(i32 %x1) 
       appears in LLVM output of let bindings with function calls.
       See bind-f-call in tests/let-bindings.crisp
       Also in the def-function-overloads add_three LLVM-IR gen

[x] 004 reading of 3.14 as a float literal is not working.
[ ] 005 reading of 314 as a long literal is not working ( defaults to int)
        ARCHITECTURAL DECISION.  Rather then infer from return-type, 
        we will probably use suffices on literals.  Need to document that and plan for it.

[x] 006 continued fallout from llvm return type being lists.
    (BUILD-CAST-IF-NEEDED #.(SB-SYS:INT-SAP #X00A501C0) #.(SB-SYS:INT-SAP #X00A00260) (INT) LONG)   <-- (int) is FROM  , whereas long is TO
    I think we need a better solution.  A helper function: get-single-return-type  or get-entire-return-type  
    And use THAT everywhere. rather than all these ad-hoc "first" and "car" calls.
    crisp-type-llvm-type-fn  

[x] 007 illegal_float_to_int_cast.crisp    UNBOUND SLOT error. 
   analyze-cast-expression /   (error 'crisp-type-error :message "Invalid cast: Cannot use 'to-...' for float-to-integer conversion. Use 'truncate', 'floor', 'ceil', or 'round' instead."
                                 :source-location location)


[x] 008  --log-level=off is not working. 


[x] 009  casting and conversion for def-type not working.  See tests/spec/018-def-type/04-casting.crisp

[x] 010  kernel type declaration throwing error when it shouldn't. tests\spec\028-metadata\04-basic-struct.crisp
   
[x] 011 - New Bug Discovered (Bug 011): ❌ When a struct uses a type-aliased field AND has setters generated (from Bug 010 fix), compilation fails with "The function CRISP.COMPILER::EXPLICIT-RETURN is undefined."
Root cause: Macro expansion ordering - setters with (return nil) are being expanded before the analyzer can intercept explicit-return
Workaround: None currently
Tests affected: Any test using both type aliases in structs AND the setter functionality
Note: Tests 04 & 06 work because they don't use type aliases; test 08 fails because it does

[x] 012 - Type Equivalence Issue: The 08-structs-and-aliases.crisp test now gets further but fails with "Type mismatch! Expected III but inferred INT" when calling the setter with an int value.
The type equivalence function (types-equivalent-p) needs to resolve aliases, but my overlay version broke builtin registration. This is getting complex - we need to carefully modify types-equivalent-p without breaking existing functionality.

[x] 013 - Recursive def-type hangs

[x] 015 - scratch cells records, when flattened, should have three slots:
          storage-ptr, storage-bytesize, and cell-offset.
          But, right now, when scratch cells are implicitly added to the parameter
          list, they only have two slots: storage-ptr and storage-bytesize.
          We should a) check that this is only true of SCRATCH CELLS, and not ALL cells.
          b) fix.

[x] 016 - This is part of the metdata for the 01-aliases.crisp
          :declared-signature (("i" :TYPE CRISP-LANGUAGE::III :RANGE (0 0)))
          Note how CRISP-LANGUAGE appears there. It should not. Crisp does
          not expose package names outside itself. 

[x] 017 - the tests\spec\028-metadata\18-implicit-scratch-cell-signature.crisp
         has a scratch cell. While it'll be in the :physical-signature, it is NOT in the :declared-signature. Therefore they are listed separately. This is almost working:
         :implicit-params (("__storage" :TYPE CRISP.COMPILER:STORAGE :ADDRESS-SPACE
                       :LOCAL :ACCESS :READ-WRITE :RANGE (0 1)))

        But note that this is "__storage". . That's wrong.  I suspect this is a consequence of bug 015, and may not be an independent bug. 

[ ] 018 - kernel names are being lower cased, not case preserved. 
        RE-VERIFIED 2026-10-13 (housekeeping review): still true (MyCamelKernel -> define @mycamelkernel, :name "mycamelkernel"). Now noted in docs/writing-crisp.md.
        THere may not be a simple fix for this. Kernel names are most definitely interned as symbols now
        and used in tons of lookups.  Changing to string will mean touching a lot of code. 
        Decide what to do. Having lower-case is not world ending.

[ ] 019 - def-kernel-exact does not generate metadata. This is low priority because if someoen 
          id using def-kernel-exact they have their own enqueue infra and wouldn't need ours.
          It's not trivial to fix, because of ... reasons.  Also def-kernel-exact wouldn't 
          even have a :declared-signature anyway. Decide later. 

[x] 020 - make-scratch-cell defaults to :address-space :global, but it should be :local.
  - [x] need to test on CUDA BEFORE fixing. Have to be able to see before / after for both PTX and SPV
  - [x] identify which tests should be manually tested
     - 07-basic-cell.crisp
     - 13-struct-on-kernel-boundary.crisp
     - 19-implicit-scratch-cell-hoisted.crisp
  - [x] reenable 09-address-space.crisp, new validator
     - 

[x] 021 - def-kernel supports arrow type declarations, but not (type a b int) style 
          >>  I suspect valid-type-p returns nil for list-based types like (cell ...) when checked in this context, causing the parser to miss the type binding entirely.

[x] 022 - (LOW)  seeing extra output from CL when running compiler.
        FIXED 2026-10-14: two sources, both redefining identical MAKE-* constructor macros.
        (1) marshall-cell / %marshall-tensor eval'd instantiate-template on EVERY expansion -- now
        %ensure-storage-struct-instantiated (src/macros.lisp) instantiates once per compilation, guarded
        on *crisp-structs* (cleared by initialize-compiler; CL macros are not).  (2) an :analyzed template
        is deliberately re-instantiated when compilation starts; ensure-template-instantiation
        (src/templates.lisp) muffles sb-kernel:redefinition-warning on that re-run only.  Also deleted the
        dead positional make-arrival-sync-handle (the def-struct's keyword constructor replaced it at
        start-up, with a warning).  8 specs byte-identical IR/SPIR-V before and after; unit 389/389,
        E2E 1490/1490, negative 350/350, adversarial 13 true + 10 known.  
        RE-VERIFIED 2026-10-13 (housekeeping review): still present (the redefining ... in DEFMACRO warnings print on every compile).

        .\bin\crisp-compile.exe --log-level=off --ir-target=ptx --metadata .\tests\spec\029-hoist-l0\07-basic-cell.crisp
        ; --- Starting Pass for Target: PTX ---
        COMMON-LISP:WARNING:
        redefining CRISP.COMPILER::MAKE-CELL_INT_GLOBAL_READ-WRITE in DEFMACRO
        COMMON-LISP:WARNING:
        redefining CRISP.COMPILER::MAKE-CELL_INT_GLOBAL_READ-WRITE in DEFMACRO
        COMMON-LISP:WARNING:
        redefining CRISP.COMPILER::MAKE-CELL_INT_GLOBAL_READ-WRITE in DEFMACRO
        ; ...All compilation passes finished.

[x] 023 - is build.lisp returning non zero even when successful?
        CLOSED 2026-10-13 (housekeeping review): no -- build.lisp exits 0 on success, on Windows and in the Linux release Docker build.

[x] 024 - ALL TESTS PASSED is always output from unit tests. Even when there are failures.
        CLOSED 2026-10-13 (housekeeping review): tests/run-ci.lisp exits 1 (or errors, under *no-quit*) on a failed report BEFORE it reaches the banner, so the banner now prints only on a pass.

[x] 025 - spec unit tests/validators were broken during last feature, and 028-metadata\18-implicit-scratch-cell-signature.crisp regressed but was not caught. 
The .metacrisp names the implicit scratch cell "__storage" which is likely wrong.
What if there are TWO?  They should really be bound by their var name. THOUGH, in fairness,
two different scopes for two different vars coulud have same name.  

Damnit.  We are CONSTANTLY breaking this stuff around the implicit args. and I thought the
validators would help prevent regressions. 

[x] 026 - multiple scratch cells not working.  
I have made new spec tests @19-multiple-scratch-cells.crisp and @24-multiple-scratch-cells-hoisted.crisp 
These tests are currently failing to even compile.

        .\bin\crisp-compile.exe .\tests\spec\028-metadata\19-multiple-scratch-cells.crisp --log-level=off
        ; --- Starting Pass for Target: GENERIC ---

        Crisp compilation failed in .\tests\spec\028-metadata\19-multiple-scratch-cells.crisp:
        Compiler bug: Carrier function CRISP-LANGUAGE::FUN-A is missing implicit argument CRISP-LANGUAGE::JEREMY.


        .\bin\crisp-compile.exe .\tests\spec\029-hoist-l0\24-multiple-scratch-cells-hoisted.crisp --log-level=off
        ; --- Starting Pass for Target: GENERIC ---

        Crisp compilation failed in .\tests\spec\029-hoist-l0\24-multiple-scratch-cells-hoisted.crisp:
        Compiler bug: Carrier function CRISP-LANGUAGE::FUN-A is missing implicit argument CRISP-LANGUAGE::ABERFORTH.


 However, even after they are fixed they STILL need proper validators. THe validators should check:
  - the LLVM-IR has the right number of arguments for the kernel (seven, 3 for each scratch, plus 1 actual)
  - the .metacrisp file has the correct :physical-signature and :implicit-params. 
  - the .metacrips indicates they are :local storage.
  - the hoist version should ensure that it compiles. 



[ ] 027 - memory leak in spec runner.  The psec runner has an unwind-protect and if there are LOTS of errors then they
backup leading to a freeze. It exhausts memory during teardown ( LLVM objects bypass their cleanup handler on the error path).

[/] 028 - IGC (Intel Graphics Compiler) miscompiles functions with array return types.
    Affected tests: 060-array/15-hoist-struct-with-array, 060-array/18-hoist-cell-of-struct-with-array
    (both marked validate-l0-compile-only as a result).

    Symptom: zeModuleCreate succeeds (SPIR-V is accepted). Kernel executes without error.
    But any function that returns a TypeArray (e.g. values__data_arr returning [4 x i64])
    produces all-zero values at runtime. Functions returning scalars or structs work correctly.

    Root cause stack:
      - Crisp generates accessor helpers like `values__data_arr(%DATA-ARR) -> [4 x i64]`
        using LLVM `extractvalue` + `ret [4 x i64]`. Correct LLVM-IR.
      - llvm-spirv translates this to a SPIR-V function with TypeArray return type.
        Legal per the SPIR-V spec; zeModuleCreate accepts it.
      - IGC JITs this to GPU machine code incorrectly. Array return values are silently zero.

    Reproducers: tests/spec/060-array/15-hoist-struct-with-array.ll
                 tests/spec/060-array/15-hoist-struct-with-array.spv
    These are the minimal reproduce cases to send to Intel with a bug report.
    Bug reported to Intel: 2026-04-01.

    Compiler workaround (Part 1, 2026-04-01, overlays/crisp-compiler-overlay.lisp):
      When (~ (accessor~ s) idx) is compiled and the accessor returns (array T N), the
      codegen now emits a two-level GEP directly into the struct's alloca instead of
      calling the accessor function:
        Before: call [4 x i64] @values__data_arr(%DATA-ARR %s4) + spill + GEP
        After:  getelementptr %DATA-ARR, ptr %s, 0, field-idx (no function call)
      Implemented via %try-inline-struct-array-field-ptr + redef of generate-node-ir
      (semantic-aref). See also: tests/spec/061-place-semantics/DESIGN.md for the
      broader architectural direction this workaround points toward.

    Compiler workaround (Part 2, 2026-04-01, overlays/crisp-compiler-overlay.lisp):
      Before calling llvm-spirv, %remove-dead-array-returning-functions scans the module
      for functions with array return types that have no uses (confirmed via LLVMGetFirstUse),
      and deletes them with LLVMDeleteFunction. compile-to-spirv is redefined in the overlay
      to call this before writing the .temp.ll file. For test 15, both values__data_arr and
      _values__data_arr are found, confirmed no-uses (Part 1 removed all call sites), and
      deleted. The SPIR-V module fed to IGC contains only the kernel function.

    Hardware validation (2026-04-02): BUFFER c reads back 0. Part 2 confirmed working
    (values__data_arr and _values__data_arr deleted from SPIR-V module), but the bug is
    broader than TypeArray return types alone. IGC also miscompiles a struct kernel parameter
    whose fields include a TypeArray — i.e. %DATA-ARR = { [4 x i64] } passed by value. The
    struct arrives in the kernel as all-zeros regardless of what the host set. This is a second
    facet of the same IGC bug. LLVM-IR, SPIR-V, and host code are all correct.

    Decision: test 15 remains validate-l0-compile-only indefinitely. Crisp will not alter its
    struct-at-kernel-boundary semantics to work around an IGC JIT bug. The feature is primarily
    targeted at def-record (which uses scalar/register layout), not def-struct with array fields.
    The Intel bug report (filed 2026-04-01) should include this second reproducer.

    Test 18 (cell-of-struct-with-array) also affected by bug 029 (write-back), so it
    remains validate-l0-compile-only regardless of this fix.

    Note: This could in principle be tested on NVIDIA via PTX (--ir-target=spv not needed),
    e.g. using a Jupyter notebook with CUDA. A task for another day.
    Follow Up: It _WAS_ tested and the PTX works.

[x] 029 - Cell-of-array and cell-of-struct-with-array write-back is broken at the compiler level.
    Affected tests: 060-array/17-hoist-cell-of-array (redesigned as read-only to work around),
                    060-array/18-hoist-cell-of-struct-with-array (compile-only).

    Symptom: (set! (~ (~ c) N) val) where c is a cell-of-array, or
             (set! (~ (values~ (~ c)) N) val) where c is a cell-of-struct-with-array,
             stores to a local alloca instead of back to the global USM pointer.
             The write never reaches GPU memory.

    Root cause: The cell dereference (~ c) loads the array/struct by value into a local temp.
    The subsequent element write targets that local copy, not the original addrspace(1) pointer.
    A proper fix requires a store-back through the original pointer after the element mutation,
    similar to how a C++ reference or pointer-based write would work.

[/] 030 - IGC (Intel Graphics Compiler) SROA-aliases sibling float allocas in differentiable kernels.
    Affected tests: 056/01-basic-struct-meta (was failing on metal as part of endeavor 103 phase B,
                    now passes via the workaround below);
                    056/03-struct-with-ct-meta (still blocked — broader form of the same bug,
                    workaround not sufficient; directive omitted with a note pending Intel fix).

    Symptom: A differentiable kernel whose shadow-struct write builds a {float, float} aggregate
    from two (or more) sibling per-field-adj allocas writes the SAME value to every slot of the
    aggregate.  E.g. on 056/01 with point={x float, y int}, the chain rule produces
    p_x_adj=4.0 and p_y_adj=3.0 (verified by reading the LLVM IR), but the grad cell reads back
    as {4.0, 4.0} on Intel Arc B580 / IGC driver 32.0.101.8737.

    Cross-check: the same LLVM IR translated to PTX via the NVPTX backend produces correct
    output (two distinct register sources feed the two stores).  So the IR is well-formed; the
    bug is downstream of Crisp, in either the LLVM-SPIRV translator's optimizer or IGC's JIT.

    Minimal reproducer: put_temp_files_here/igc-bug-report/ contains
      - bug.ll      : 108-line LLVM IR with no Crisp-specific types
      - bug.spv     : translated via the bundled llvm-spirv (LLVM 22.0.0git)
      - bug.ptx    : NVPTX output proving the IR is correct
      - loader.cpp  : Level Zero host that runs bug.spv and prints the 8 output bytes
      - README.md   : description, system info, reproduce steps
    Bug to be reported to Intel 2026-05-18 (Monday).

    Compiler workaround (2026-05-16, overlays/):
      - overlays/crisp-llvm-bindings-overlay.lisp: bind LLVMSetVolatile.
      - overlays/crisp-compiler-overlay.lisp: new compiler-internal pseudo-op
        (crisp.compiler::%volatile-read SYM), an analyzer that tags the underlying
        var-read in *volatile-var-reads*, a generate-node-ir override on semantic-var-read
        that calls LLVMSetVolatile on the load when tagged, and an updated
        %build-shadow-ctor-form that wraps each leaf adj sym in (%volatile-read ...).
      Surgical: only the shadow-write's leaf-adj loads emit `load volatile`; chain-rule
      intermediates remain non-volatile.  This is enough for 056/01.

    Workaround insufficiency (2026-05-16): 056/03 has 7 chain-rule intermediate adj allocas
    plus the 4 per-field leaves.  The workaround leaves the intermediates non-volatile, and
    IGC SROA-aliases THEM too — the chain rule breaks before reaching the leaves.  Symptom:
    p1.x analytical reads back as 1.0 (= seed_grad) instead of 5.0.  Broadening the
    workaround to mark every adj load volatile is feasible but more invasive; deferred
    pending the Intel fix.

    When IGC ships the fix:
      - Remove the %volatile-read pseudo-op and LLVMSetVolatile binding from the overlays.
      - Re-tag 056/03-struct-with-ct-meta with its full VERIFY-AUTODIFF directive.
      (Location note: the workaround was folded out of overlays/ into src/ at some point
      after this was written -- it now lives in src/analysis/core.lisp (*volatile-var-reads*,
      analyze-%volatile-read-expression), src/codegen.lisp (the two LLVMSetVolatile sites)
      and src/autodiff.lisp (%build-shadow-ctor-form).  Remove it from THERE.)

    RETESTED 2026-08-14 (bug sweep).  STILL BROKEN, and the driver hypothesis is now dead:
    the GPU driver has advanced TWICE since this was filed, 32.0.101.8737 -> 32.0.101.8864
    (dated 2026-07-16), and both the minimal reproducer and the real spec fail identically.

      - Minimal repro rebuilt and rerun on 8864: still {4.0, 4.0}, expected {4.0, 3.0}.
      - 056/03 with its VERIFY-AUTODIFF directive temporarily restored, on BMG:
            p1.x: analytical=1.0            numerical=4.9972534   (expected 5.0)
            p2.x: analytical=1.05510146e-29 numerical=2.9983518   (expected 3.0)
        Note the NUMERICAL column is correct -- the forward kernel is fine, only the
        backward is miscompiled.  p1.y=6.0 came back CORRECT, so it is not a blanket
        failure; one sibling aliases and its neighbour does not.

    THE TRANSLATOR IS EXONERATED -- this was left open above ("either the LLVM-SPIRV
    translator's optimizer or IGC's JIT") and is now settled as IGC.  Three checks:
      1. bug.ll re-translated with the current bundled llvm-spirv -> output is
         BYTE-IDENTICAL to the bug.spv committed in May.  The translator has not
         changed and is not sensitive to anything we have done since.
      2. bug.spv disassembled (llvm-spirv -to-text, see igc-bug-report/bug.spt): the
         SPIR-V is CORRECT.  Four distinct `Variable`s (32 33 34 35); two distinct
         `Load`s (%55 from 34, %56 from 35) feeding CompositeInsert at indices 0 and 1.
         The distinction the device loses is still present in the SPIR-V we hand it.
      3. 056/03's backward LLVM IR at HEAD, traced by hand: anf-t-1_adj=5.0,
         anf-t-2_adj=3.0, p1_y_adj=6.0, p2_y_adj=4.0 -- all four correct.  Worth stating
         because the AD engine was rewritten underneath this bug twice since May
         (endeavour 145's VJP registry, 149's primal replay) and the old "IR is correct"
         claim could no longer be assumed.

    WHERE THE ALIASING ACTUALLY BITES (refines the note above): p1.x reads back as 1.0,
    which is the value held by anf-t-3_adj / -6_adj / -7_adj -- i.e. the INTERMEDIATE
    chain-rule adjs collide, not the leaves.  That is exactly why the leaf-only volatile
    workaround is sufficient for 056/01 and not for 056/03, and it means any broadened
    workaround has to cover intermediates.

    OPTION ON THE TABLE (not taken yet, wants a decision): broaden %volatile-read from
    the leaf adjs to EVERY adj read.  Deferred in May "pending the Intel fix"; that fix
    has now not arrived across two driver releases, so the deferral is worth revisiting.
    Cost is real -- volatile defeats mem2reg/SROA promotion of the adj allocas, so every
    Intel backward kernel gets slower, not just the broken ones.  056/03 is a direct
    pass/fail oracle for whether it even works.  Measure before adopting.

[x] 031 - Intel BMG OpenCL ICD breaks VERIFY-AUTODIFF forward FD step.  Level Zero
    CLOSED 2026-08-14 (bug sweep).  Closed as ROUTED AROUND, not as repaired: the
    OpenCL ICD defect is Intel's and was never fixed by us, but nothing in Crisp
    drives OpenCL any more (endeavor 112 ported the runner to Level Zero), so it
    cannot affect us.  Re-verified today on driver 32.0.101.8864 -- all four
    affected specs pass under --differentiate:
      092-dotimes/07-diff-float-accum            PASS
      093-loop-vector-stride/04-diff-scale       PASS
      105-tensor-and-grid-stride/12-diff-tensor-sum  PASS
      107-differentiate-loop-and-stride/01-elemwise-scale  PASS
    The bug-report folder at put_temp_files_here/intel-bmg-opencl-regression/
    remains filed-and-ready if we ever want to send it; it is optional.
    REOPEN ONLY IF an OpenCL runtime is reintroduced (VERIFY-AUTODIFF still has an
    :opencl runtime selectable by directive -- see verify-autodiff-runtime-selection).

    is unaffected — diagnosed 2026-05-23 via standalone L0 probe.  See
    put_temp_files_here/bmg-bug-031/.
    The driver update around 2026-05-19 (immediately before endeavor 111 Phase 0)
    almost certainly caused the regression on the OpenCL side.  Not yet reported to
    Intel — see Status / next steps below.

    Affected tests (all VERIFY-AUTODIFF specs that worked before the driver update):
      - 092-dotimes/07-diff-float-accum
      - 093-loop-vector-stride/04-diff-scale
      - 105-tensor-and-grid-stride/12-diff-tensor-sum
      - 107-differentiate-loop-and-stride/01-elemwise-scale
      - 109-tile-stride-hardware-stride/15-diff-tile-stride
        (deleted in endeavor 111 Phase 0; will be reintroduced after workgroup-stride lands
        and is subject to the same driver bug until then)

    Symptom: deterministic, reproduces individually with
      `sbcl --script .\tests\run-specs.lisp --differentiate --filter=07-diff-float-accum`
    The analytical gradient (read back from the backward kernel) is correct, but the
    numerical FD value computed by running the forward kernel at x ± h returns garbage.
    Example from 092/07 (expected: analytical=5.0, numerical≈5.0):
      Running Spec: 07-diff-float-accum (Verify-Autodiff)... FAIL (FD vs analytical | atol=0.005):
        x: analytical=5.0 numerical=7502.499 diff=7497.499

    Diagnosis pointers:
      - Compiler output is correct: the analytical-side backward kernel produces the
        expected gradient, so SPV generation and backward-kernel codegen are fine.
      - Failure is in forward-kernel execution on the device.  Either the output buffer
        is not being initialized between launches, or the kernel is being JIT'd with a
        bug that yields wildly wrong arithmetic.
      - Same SPV was passing before the driver update.  Pre-update baseline (per memory
        snippet) was 693/693 E2E + the same VERIFY-AUTODIFF specs PASS.

    Status (2026-05-23): standalone Level Zero loader at
    put_temp_files_here/bmg-bug-031/loader.cpp dispatches the EXACT SAME SPV pair
    (092-dotimes/07-diff-float-accum forward + _grad) on BMG and produces correct
    results:
      f(x+h) = 15.005   f(x-h) = 14.995
      FD numerical df/dx  = 4.99916  (within atol 5e-3)
      Backward analytical = 5.0      (exact)
      MATCH
    Since both runtimes JIT through IGC, the SPV and the GPU machine code are not
    the regression.  The bug is in Intel's OpenCL ICD layer (command-queue
    dispatch / argument binding / buffer state — something the L0 path skips).

    Path forward (Phase 1c.2): port tests/verify-autodiff-runner.lisp from OpenCL
    to Level Zero.  The loader.cpp covers every L0 verb the runner needs (USM alloc,
    kernel arg set, group dispatch, sync).  Once ported, all five affected specs
    should come back to life under VAD.

    No Intel bug to file as a compiler-side reproducer — the OpenCL ICD regression
    is in Intel's domain to track via their own telemetry.  Worth flagging informally
    if we have a contact, but no contained-repro report is owed.

    Update (2026-05-23): bug-report folder at put_temp_files_here/intel-bmg-opencl-regression/
    ready to file (forward.spv + backward.spv + loader_l0.cpp + loader_opencl.cpp + README.md;
    no Crisp jargon).  Runner has been ported to Level Zero (endeavor 112), all four
    affected VAD specs PASS again under --differentiate, suite back to 716/716 green on
    both passes.  Intel filing is now optional cleanup, not a blocker.

[x] 032 - AD gradient drops scalar factor through workgroup-stride inside tile
    pipeline.  Discovered 2026-05-23 while adding VERIFY-AUTODIFF coverage to the
    111 specs (endeavor 112 Phase 1c.2.f).  Fixed 2026-05-24.

    Repro: tests/spec/111-load-and-store-tile/15-ad-tile-scale-1d.crisp with the
    VERIFY-AUTODIFF directive enabled.  Kernel is

      (let ((tile (make-scratch-vector float 4)))
        (load-tile-at A tile (0))
        (workgroup-stride tile (lx)
          (set! (~ tile lx) (* 2.0f (~ tile lx))))
        (store-tile-coords tile C (0)))

    forward computes C[i] = 2 * A[i], so f(A) = sum_i C[i] = 2*sum_i A[i] and
    df/dA[k] = 2.0 for every k.

    On metal under the L0 runner: numerical (FD) reports ~2.0 correctly, but
    analytical (backward) reports exactly 1.0 — the workgroup-stride scale factor
    of 2 is silently dropped from the gradient.  The fact that the result is
    exactly 1.0 (not 0, not some small drift) suggests the scale step is being
    treated as identity by the AD pass rather than its derivative not being
    propagated.

    Suspect: %workgroup-stride-bwd interaction with load-tile-at-bwd /
    store-tile-coords-bwd.  Either the workgroup-stride body's adjoint is being
    overwritten by load-tile-at-bwd's accumulate-into-tile_ADJ step, or the
    transform-on-tile pattern is not being walked by generate-backward-walk.

    Status: not blocking.  111/15 is currently a compile-only spec (no VERIFY-AUTODIFF
    directive) with a TODO comment pointing at this bug entry; the underlying compile
    + AD passes complete, only the on-metal gradient is wrong.  Tracked for follow-up.

    Resolution (2026-05-24): the actual bug was a stack of four AD-walker holes
    around WHEN / UNLESS / local-scratch tiles, each one masking the next.  All
    four fixes are in overlays/crisp-compiler-overlay.lisp:

      1. generate-backward-walk's process-form had no WHEN or UNLESS clause, so
         workgroup-stride bodies (which expand to WHEN guards) were skipped
         entirely by the AD walker.  Added: rewrite WHEN to (if c body nil) and
         UNLESS to (if c nil body), then route to the existing IF clause.

      2. process-form's SET! clause only emitted backward when the target was
         in OUTPUTS; for set! into a local-scratch tile (target neither input
         nor output) it fell through to (t nil) and emitted nothing.  Added
         a third gated branch that emits the consume + reset pair (val_adj +=
         tile_ADJ[indices]; tile_ADJ[indices] := 0).  Gated on the new
         scratch-tile-syms hash table so unrelated targets keep old behavior.

      3. %handle-single-value-backward's (~ ...) clause routed indexed reads
         on non-input sources through the scalar fallthrough -- emitting
         (set! ,(local-adj src) ...) which both polluted adjoint-map with src
         and emitted a scalar add into what was actually a tensor.  The wrap-
         let then bound (src_ADJ 0.0), shadowing the auto-allocated scratch
         tensor binding for src_ADJ.  Added a fourth branch that emits an
         indexed add into src_ADJ when src is in scratch-tile-syms.

      4. %collect-locally-bound-vars walked LET / DOTIMES / IF / PROGN but
         not WHEN / UNLESS, so adj allocas for vars bound inside a WHEN body
         (e.g. the ANF temps for the workgroup-stride's per-iter scale step)
         were missing from the DOTIMES iter-local-reset list.  They
         accumulated across iterations and produced exactly-scaled-wrong
         gradients (numerical=2.0, analytical=6.0 for the 4-iter case).
         Added WHEN / UNLESS clauses to %collect-locally-bound-vars.

    All four functions had to be redefined whole in the overlay (lexical
    scoping means inner (cond ...) clauses can't be patched independently).
    The fixes should merge cleanly back to src/autodiff.lisp.

    Confirmed by tests/spec/111-load-and-store-tile/15-ad-tile-scale-1d.crisp
    which is now a full VERIFY-AUTODIFF spec.  Suite 716/716 on both default
    and --differentiate.
[x] 033 --debug/GENERIC c-t accessor emits an env-dependent garbage-typed return.
        FIXED 2026-08-14 — see "FIXED" below.  The title and the whole first half of this
        entry describe SYMPTOMS, not the bug: it is neither about c-t accessors nor
        env-dependent.  Kept verbatim as a record of what the symptoms looked like.
        Under `--debug` (no -O0 stripping), a 2D-float matrix's c-t accessor functions
        (align__ / contiguous_term__tensor_float_2_global_compact_last) survive to
        clang verification. Their body builds a DEAD tensor (param marshalling) then
        `ret i32 0` — but the return constant's TYPE is fragile: locally it prints
        `ret i32 0` (valid), on the CI build it printed `ret bfloat 0xR8000000000000000`
        (a mistyped constant) -> "value doesn't match function result type 'i32'".
        Surfaced by 132-mma-fundamentals/01 (first plain 2D-float-matrix GENERIC spec
        in the CI --use-binary --debug pass). NOT caused by the MMA work.
        NOT reproducible: clean + deterministic on Windows LLVM-21 AND in a CI-matching
        Linux+LLVM-21 Docker container -> appears to be build-heap-dependent
        uninitialized memory (the garbage bytes depend on the specific compiled
        crisp-compile binary, not the source). Likely fix: these dead c-t accessor
        functions should not be emitted as runtime bodies (c-t values resolve at
        compile time), OR the return constant must be built with an explicit i32 type
        rather than a resolved-type that can read uninitialized memory. Verifiable
        locally for no-regression even without reproducing the garbage.

    UPDATE (root cause narrowed): it's a null/garbage pointer into a DIBuilder call in
    generate-debug-info (src/codegen.lisp) — a genuine MEMORY FAULT under --debug, not
    mere garbage.  On CI (Linux) it corrupts into a garbage-typed `ret` that clang/llc
    reject; on our Windows build the SAME class of bug crashes ("Unhandled memory fault
    at #x6").  LOCAL REPRO FOUND: `crisp-compile --debug tests/spec/056-struct-at-kernel-
    boundary/07-struct-with-ct-hoist.crisp` memory-faults on Windows (compiles clean
    without --debug).  Which spec faults is BUILD-HEAP-DEPENDENT (CI hits 01; Windows
    hits 056/07).  The fault is in LLVMDIBuilderCreateFunction for a kernel that has a
    struct param / void return (di-file and di-fn-type are non-null at the call, so the
    bad pointer is deeper — likely the struct->di-type via create-basic-type with a
    bad size, or a null Scope).  One contributing latent bug: get-or-create-di-type
    returns a raw (cffi:null-pointer) for the :void category (codegen.lisp ~L28), which
    is packed into the DIBuilder param-type array — but replacing that alone did NOT fix
    056/07, so there's a second null source in the struct/kernel debug-type path.
    MITIGATION shipped: SKIP-WITH[--debug] on the MMA specs (01/02).  Proper fix (make
    generate-debug-info null-safe for struct params / void, and resolve enum/struct
    di-types correctly) is a focused follow-up, now locally reproducible via 056/07.

    UPDATE 2026-07-17 (Endeavor 138 — a SECOND null-site, in make-view codegen):
    The first --binary --debug CI pass over 138 memory-faulted on the RING specs
    01/03/06 (make-async-barrier-ring / ring-get).  This is the SAME --debug DIBuilder
    fault family, but NOT the function-signature path above — isolated on Windows:
      - `crisp-compile --ir-target=ptx --debug` of a rank-3 make-scratch-tensor with NO
        ring-get  -> compiles clean (exit 0).
      - the SAME kernel WITH `(ring-get ...)` in the body  -> memory fault at #x5 / #xFFF…
    So `ring-get` -> `semantic-make-view` codegen creates a bad DIBuilder node (a debug
    LOCATION or a local-var/type node) that only faults at `llvm-di-builder-finalize`
    (the crash bottoms out in COMPILE-FILES' unwind-protect CLEANUP -> finalize, not in
    codegen proper).  A plain make-scratch-matrix (no view) is fine, so the site is the
    make-view path specifically (`%get-di-location` / the offset-node debug loc, or a
    view-type di-type).  Build-heap-dependent WHICH ring spec faults: the local Windows build
    crashed on 01/03/06, but CI's Linux build crashed on 05 (which passed locally) — so the
    faulting SET varies by build; you cannot skip just the locally-observed subset.
    MITIGATION: SKIP-WITH[--debug] on ALL 138 ring/make-view specs (01/02/03/04/05/06), like
    the 132 cluster.  The errors/* specs need no skip — they fail at ANALYSIS (before any
    make-view debug codegen).  Proper fix should audit make-view codegen for null/garbage
    DIBuilder args in addition to generate-debug-info.  (General caution: any spec exercising
    make-view — incl. make-cell/vector/matrix/tensor outside 138 — could surface this on some
    build under --debug --binary until 033 is actually fixed.)

    META (why this stayed hidden): the IN-PROCESS spec runner calls compile-module with a
    NULL di-builder (run-specs.lisp:766) — so in-process `--debug` generates NO debug info
    and tests nothing.  Only `--use-binary` forwards `--debug` to crisp-compile.exe and
    actually exercises the debug path.  Wiring debug-p into the in-process runner would let
    the cheap path catch these (separate follow-up).

    2026-08-12 (endeavour 146): two more data points, and a PLATFORM SPLIT worth recording.

    - 145/18-ring-staged-vjp-bmg faults on BOTH Linux (CI, ubuntu-latest) and Windows —
      "Memory fault at address 5".  It was one of only four specs in 145 without the skip;
      the other three (14, 15, 17) are clean, so the trigger is the scratch RING under
      --debug specifically.  Now carries SKIP-WITH[--debug] like its 13 siblings.
      VERIFIED PRE-EXISTING, not assumed: reproduced identically with src/ and overlays/
      checked out at the 145 merge (5a6eebd) and rebuilt.

    - 056-struct-at-kernel-boundary/07-struct-with-ct-hoist faults on WINDOWS ONLY —
      "Memory fault at address 6" — and PASSES on the CI Linux runner (which reported
      963/964 with 145/18 as the sole failure).  Deliberately NOT skipped: a skip would
      also suppress it on Linux, where it works, and cost real coverage to silence a
      local-only symptom.  Consequence to know about: the full `--use-binary --debug`
      phase cannot go green on a Windows dev box until 033 is fixed, even when CI is green.
      Do not "fix" that by adding a skip.

    The address varying with the spec (5 here, 6 there) is consistent with the
    garbage/null DIBuilder-arg theory above rather than one specific null pointer.

    FIXED 2026-08-14.  It is NOT a DIBuilder null/garbage-argument bug.  Every theory in the
    notes above was tested and cleared; the whole "bad pointer into a DIBuilder call" framing
    was wrong, and the last paragraph's inference from the varying fault address was wrong too.

    ROOT CAUSE: LLVM's IRBuilder CONSTANT-FOLDS.  An arithmetic build call whose operands are
    both compile-time constants does not produce an instruction -- it returns a Constant.  In
    056/07 the `:c-t` struct fields make (* 2.0 3.0) fold to the Constant `float 6.000000e+00`,
    and %ATTACH-DEBUG-LOC then handed that to LLVMInstructionSetDebugLoc, whose implementation
    is an UNCHECKED unwrap<Instruction>(Inst)->setDebugLoc(...).  Undefined behaviour; on
    Windows it dereferences a garbage vtable and dies at #x6.

    MEASURED at the attach site with LLVMIsAInstruction / LLVMIsAConstant:

        [attach] node=SEMANTIC-MUL   INSTRUCTION?=NO   CONSTANT?=YES
                 value = float 6.000000e+00                      <-- the fold
        [attach] node=SEMANTIC-CALL  INSTRUCTION?=yes  CONSTANT?=no
                 value = %call_tmp = call float @x__point(%POINT %p15)

    Skipping the attach for the non-instruction let the SAME compile run to completion through
    llvm-di-builder-finalize.  Fix = bind LLVMIsAInstruction (llvm-bindings overlay) and guard
    %ATTACH-DEBUG-LOC with it (compiler overlay).  The DILocation is still created and returned,
    so callers that thread it are unaffected; a folded constant simply has no instruction to
    carry a location.

    "BUILD-HEAP-DEPENDENT" IS WRONG and cost real time -- it is deterministic, and keyed on
    whether a spec contains FOLDABLE CONSTANT ARITHMETIC.  That also unifies the symptom family
    the notes above treated as separate: the 138 make-view / ring-get faults fold constant
    offsets the same way, and CI's "garbage-typed ret" is the same UB landing differently on
    another platform.  There was never a second null source.

    HOW IT WAS FOUND, since the notes above chased the wrong call for months: wrap the DIBuilder
    bindings so each logs ITS ARGUMENTS AND FLUSHES BEFORE CALLING, then read the last line.
    The first pass "proved" the fault was inside LLVMDIBuilderCreateFunction -- but only because
    LLVM-SET-SUBPROGRAM and the debug-LOCATION calls had not been wrapped.  With those added,
    generate-debug-info returns normally and the fault moves to %ATTACH-DEBUG-LOC.  If you are
    ever tempted to conclude "the fault is in call X" from a trace, first confirm there is no
    UNWRAPPED call between X and the crash.

    A SEPARATE LATENT BUG, found on the way and NOT the cause (verified -- correcting it alone
    still faulted): every size_t length in the DIBuilder bindings is declared :unsigned-int,
    i.e. 32-bit where LLVM reads 64 -- llvm-di-builder-create-file (x2),
    -create-compile-unit (x5), -create-function (x2), -create-basic-type (x1).  Worth fixing on
    its own.  (num-parameter-types IS `unsigned` in the C API and is correct as-is.)

    RETESTED 2026-08-14 (bug sweep).  STILL BROKEN, unchanged.  The documented local repro
    still faults identically at HEAD:
        ./bin/crisp-compile.exe --debug tests/spec/056-struct-at-kernel-boundary/07-struct-with-ct-hoist.crisp
        -> Unhandled memory fault at #x6  (exit 1)
    Same address as recorded, so the faulting site has not moved with the current build heap.
    This remains the bug gating a green --use-binary --debug phase on a Windows dev box, and
    the standing instruction above still applies: do NOT silence 056/07 with a skip, because
    it passes on the CI Linux runner and a skip would cost that coverage too.

[x] 034 - CUDA multi-K-step SLM-staged tiled matmul miscomputes with non-uniform inputs.
        Discovered by the Endeavor 134 on-metal MMA test harness (host-reference C=A·B via
        the hoist's --mma-test) on RunPod (RTX), 2026-07-08.  FIXED 2026-07-08.

        ROOT CAUSE (not what the title guessed - not multi-K-step, not the kernel/codegen):
        the CUDA HOIST's %cuda-emit-local-scratch-tensor-arg hardcoded EVERY local scratch
        tile's shared-memory offset to 0, so a kernel with >1 SLM tile (06's A-tile + B-tile)
        had them fully ALIAS.  The kernel stages A-tile (128 floats), then stages B-tile at
        the same offset 0, clobbering A-tile elements 0-63 = rows 0-7.  So C's top M-half was
        wrong, bottom half (rows 8-15, elements 64-127) correct.  CUDA-only (L0 gives each
        local arg a separate zeKernelSetArgumentValue(nullptr) SLM region).  Masked by the old
        A=B=1 benchmark (clobbering A with identical B data is invisible).

        DIAGNOSIS METHOD (fast, no GPU needed): computed the host reference locally and diffed
        it against the device BUFFER c from the pod log -> rows 8-15 exact, rows 0-7 wrong with
        a period-3 (B-structure) pattern -> elements 0-63 = B-tile footprint -> checked the
        generated .cu: both a_tile_ptr=0 and b_tile_ptr=0 -> confirmed in PTX (both tile bases
        feed ld.shared from param=0).

        FIX (overlays/hoist-cuda/crisp-hoist-cuda-overlay.lisp, commit 8f3168b): give each
        local tile a running CUMULATIVE byte offset (*cuda-shared-scratch-offset*, reset per
        kernel in emit-kernel-args).  The launch already allocates the summed size
        (compute-total-shared-bytes), so no other change needed.  b-tile@0, a-tile@256,
        total 768 = launch alloc.

        VERIFIED ON METAL (RTX, RunPod, 2026-07-08): 132/06 BUFFER c now == host reference
        exactly; 132-mma-fundamentals suite 11/12 -> 12/12.  Local suite 867/867 (06 SKIPs
        without nvcc).  CAVEAT left in the overlay comment: raw cumulative sizes assume uniform
        element size across tiles; a mix of 4- and 8-byte tiles would need per-tile alignment
        plus a matching compute-total-shared-bytes.

        SYMPTOM: tests/spec/132-mma-fundamentals/06-tiled-matmul.crisp (a synchronous
        SLM-staged tiled matmul, C[16x8] = A[16xK].B[Kx8], K a runtime multiple of 8) is
        MMA_WRONG under the harness with K=16 (2 K-steps).  Hand-check C[0][0]: reference
        = 30 (Sum_{k=0..15} (k%5)*((8k)%3)), device returned 13.

        SCOPE / what still works (so this is a NARROW bug, not generic):
          - 132/04, 05, 09 (CUDA, register-only, SINGLE K-step) all MMA_CORRECT.
          - 132/09 with MMA-SCALE 2 correct (C[0]=32=2x16), so accum-op / scale path is fine.
          - 133/12-tiled-matmul-bmg (L0/BMG, ALSO SLM-staged, 2 K-steps, shape 8 16 8) is
            MMA_CORRECT.  So the fault is CUDA-specific (or (16 8 8)/M=16-tile-specific),
            NOT generic multi-K-step SLM.

        WHY IT WASN'T CAUGHT BEFORE: earlier matmul validation (benchmarks/matmul, 2026-07-05)
        used A=B=1 -> C=K, which masks layout/staging errors.  The harness's non-uniform fill
        (A[i]=i%5, B[i]=i%3) exposes them.  The reference is trustworthy: 04/05 use the same
        col-major B and the same SLM-agnostic reference and pass, so the reference math is
        correct -> the KERNEL output is genuinely wrong.

        LEADING THEORIES (CUDA multi-K-step SLM path):
          (1) 2nd-K-step staging: load-tile-at B B-tile ((* kt 8) 0) at kt=1 reads the
              wrong B slice into SLM, or the SLM tile is stale/raced across sync-workgroup.
          (2) register C-tile accumulator not carried correctly between K iterations.
          (3) an M=16 A-tile fragment-layout issue on re-load (133/12 uses M=8).

        VERIFICATION EXPERIMENT (not yet run): a K=8 SINGLE-step SLM variant of 06 -> if it
        PASSES, the bug is multi-K-step accumulation/re-staging (theory 1/2); if it FAILS,
        the bug is SLM staging itself (independent of the K-loop).  One new spec + one pod run.

        STATUS: 132/06's TEST-HOIST[CUDA] wiring is CORRECT (it went red on a real bug).
        Locally 06 SKIPs (no NVIDIA GPU), so the local suite stays green; only GPU-CI/RunPod
        sees the red.  Left wired (visible reminder) pending the morning's investigation.

[x] 035 - :contiguous-term :col-major is silently ignored by the SPV cooperative-matrix loads.

        FIXED 2026-08-14 — but the fix is a COMPILE-TIME REFUSAL, not the feature.  Read the
        "what the hardware said" section below before assuming this is a capability.

        FOUND 2026-07-28 during endeavor 145 (MMA autodiff) P3b design, while checking
        whether the backward's transposed operands could ride a ColumnMajor operand read
        instead of an explicit transposing SLM staging.  NOT chased — 145 P3b routes around
        it by staging transposes explicitly — but it is a forward-path correctness concern
        that deserves its own look.

        SYMPTOM: declare a matrix (matrix float ... :contiguous-term :col-major), load a B
        fragment from it on BMG, and the emitted CooperativeMatrixLoadKHR carries
        MemoryLayout = 0 (RowMajorKHR) — the SAME constant as the row-major A operand:

            4 Constant 15 125 0
            7 CooperativeMatrixLoadKHR 292 293 256 125 260 0   ; A, row-major
            7 CooperativeMatrixLoadKHR 294 295 265 125 260 0   ; B, declared COL-major

        Expected MemoryLayout = 1 (ColumnMajorKHR) on the second load.

        WHY IT LOOKS LIKE A REAL BUG (the chain should work):
          - :col-major DOES canonicalize to :first — src/types/validation.lisp:143.
          - %get-tensor-ct reads index 5 of the canonical 6-tuple — src/analysis/structs.lisp:1307.
          - %coop-layout-of maps :first -> 1, else 0 — src/mma.lisp:249.
        So the declared intent is being lost somewhere between the def-type and the analyzed
        tensor node that %coop-layout-of inspects.  Prime suspect: the node handed to
        %coop-layout-of does not carry the declared c-t (get-single-value-type /
        canonicalize-type-specifier returning a shorter or defaulted tuple, which
        %get-tensor-ct silently reports as :last).

        WHY IT WAS NOT CAUGHT: an on-metal probe of exactly this kernel still printed
        MMA_CORRECT.  The hoist's host reference is STRIDE-AGNOSTIC (it indexes
        b_ptr[kk*b_str0 + j*b_str1] using the same declared strides), so a wrong layout and
        wrong strides can CANCEL in the comparison.  That makes the bug invisible to the
        --mma-test harness and means "MMA_CORRECT on a col-major operand" is not evidence
        that the col-major path works.  This is the same class of masking as bug 034's
        A=B=1 fill.

        SCOPE: SPV/cooperative-matrix only.  PTX is unaffected — the layout there is baked
        into the mma.sync intrinsic variant (row.col), not read from the tensor type, which
        is why 132/02's col-major B has always been correct.  All shipped SPV MMA specs
        (133/*, 142/*, 144/*) declare B :row-major, so nothing in the suite exercises the
        broken path — which is also why no test went red.

        SUGGESTED FIRST STEP: in %coop-layout-of, log (or assert on) the canonical type it
        receives for a known col-major operand; that immediately distinguishes "the node
        lost the c-t" from "%get-tensor-ct read the wrong index".

        ROOT CAUSE (2026-08-14) — and the standing theory above was WRONG in an instructive way.
        The declared c-t was NOT being lost.  Measured leg by leg:

            :col-major -> canonicalize            (TENSOR FLOAT 2 :GLOBAL :COMPACT :FIRST)  OK
            through a def-type alias              :FIRST -> layout 1                        OK
            into the kernel param's MANGLED type  TENSOR_FLOAT_2_GLOBAL_COMPACT_FIRST       OK
            canonicalize-type-specifier of THAT   (TENSOR_FLOAT_2_GLOBAL_COMPACT_FIRST)     <-- 1-ELEMENT LIST
            %get-tensor-ct index 5 of that        :LAST (its documented default)            <-- layout 0

        The operand type arrives at the load site INTACT.  %coop-layout-of then resolved it with
        CANONICALIZE-TYPE-SPECIFIER, which cannot expand a MANGLED tensor symbol and simply wraps
        it in a list; %get-tensor-ct read index 5 of a 1-element list, found nothing, and returned
        its default.

        WHAT THE OLD BEHAVIOUR ACTUALLY WAS -- and the title's word "ignored" is exactly right,
        which I initially got wrong.  :col-major was a COMPLETE NO-OP on this path, not a
        half-applied setting: %coop-tensor-ptr+stride picks its stride FROM the layout it is
        handed (src/codegen.lisp, `(stride (if (= layout 0) s0 s1))`), so a dropped layout took
        the stride down with it and the operand was read COHERENTLY row-major.  I first read the
        A and B loads carrying different stride operand ids as evidence the stride had followed
        the declaration; they were merely different FunctionParameters for different tensors, and
        proved nothing.  The practical consequence matters: a spec that declared :col-major was
        silently compiled as :row-major, byte for byte.

        THE FIX (overlays/, belongs in src/mma.lisp): resolve with %TS-CANONICALIZE-TENSOR-TYPE
        (src/analysis/control.lisp) instead -- it already handles all three shapes, alias, list
        form, and mangled symbol via UNMANGLE-TEMPLATE-STRUCT-NAME.  Reuse, not a second
        implementation.  %GET-TENSOR-CT is deliberately UNTOUCHED: its docstring promises only to
        read "a canonical tensor type 6-tuple", which is exactly what it does; the caller was
        violating that contract.

        ONE TRAP, worth 10 minutes to whoever folds this back: UNMANGLE-TEMPLATE-STRUCT-NAME
        returns PLAIN SYMBOLS (FIRST, GLOBAL, COMPACT), not keywords.  Without the keyword
        normalisation the (eq ct :first) test still fails and the bug survives a "correct" fix.
        src/macros.lisp:699 already carries the same cond for the same reason.

        WHAT THE HARDWARE SAID — the fix works, and then Intel declines.  All measured on BMG,
        driver 32.0.101.8864, build log read via zeModuleBuildLogGetString (the dumper is at
        put_temp_files_here/b035/buildlog.cpp and is worth keeping):

            col-major A operand   zeModuleCreate 0x70000004 (MODULE_BUILD_FAILURE)
                                  undefined reference to `__builtin_spriv_OpJointMatrixLoadINTEL_
                                    PackedA_ColumnMajor_SG16_8x8_i32_4_global_v8i8_pi32_i32'
            col-major B operand   same, PackedB_ColumnMajor_SG16_8x16_i32_8_...
            col-major accumulator BUILDS FINE (that builtin exists) but computes the WRONG
                                  RESULT on metal: C[0][1]=12 against a reference of 18.

        So the docstring's long-standing claim -- "Intel has no ColumnMajor-B coop builtin" -- is
        TRUE, now with the exact missing symbol rather than folklore, and it is not B-specific:
        the A load is missing too.  The accumulator is a THIRD behaviour and its root cause is
        UNDETERMINED (ours or IGC's -- the strides reach the instruction as runtime
        FunctionParameters, so the SPIR-V does not settle it).  That question is open.

        RESOLUTION: refuse a col-major coop-matrix operand at COMPILE time on :spirv, with a
        message naming the reason and the workaround (stage an explicit transpose into scratch).
        Refusing beats failing at zeModuleCreate with a mangled builtin name, and beats silently
        transposing behind the user's back.  The accumulator is refused CONSERVATIVELY; if anyone
        chases that root cause and fixes it, flip spec 14 back to the positive on-metal version.

        SPECS: 133-mma-spv/13-col-major-operand-refused-bmg and 14-col-major-accum-refused-bmg,
        both COMPILE-WITH[...]: FAIL "cannot be :col-major".  PTX is untouched (%coop-layout-of is
        only called on the :spirv branches; 132 stays 12/12).

        DOCS: docs/topology.md "Operand layout: Intel MMA operands must be :row-major" (staged
        with the other MMA docs), plus a short cross-reference in docs/ideal_001.md's Contiguity
        section, where someone choosing :col-major will actually be reading.

        A NOTE ON THE ORIGINAL PROBE, because it nearly misled the fix: the tiled MMA kernels load
        fragments from SLM TILES, not from the global matrix, and a make-scratch-matrix tile is
        row-major by construction.  MemoryLayout=0 is CORRECT there.  Reproducing this honestly
        needs a fragment loaded DIRECTLY from a declared col-major global (133/10's shape).

        THE ENTRY ABOVE WAS WRONG ABOUT COVERAGE, and it matters.  It said "All shipped SPV MMA
        specs (133/*, 142/*, 144/*) declare B :row-major, so nothing in the suite exercises the
        broken path -- which is also why no test went red."  In fact FOUR did declare a col-major
        B: 133-mma-spv 02-hello-mma, 04-mma-via-tile, 05-mma-via-tile-multi and 09-accum-op-body.
        They passed because the declaration was a no-op (see above), so the suite was green while
        four specs asked for something the backend cannot do.  The refusal is what surfaced them --
        the guard has teeth, demonstrated the hard way rather than by a contrived test.

        Those four are ports of their 132 NVIDIA twins and inherited the col-major B along with
        its rationale, "to match the canonical row.col MMA" -- true on NVIDIA, meaningless on
        SPIR-V, and 133's own BMG specs (10/11/12) already declared B :row-major with a comment
        saying why.  All four are now :row-major, which is what they were ALREADY COMPILING TO.
        The edit is codegen-identical; that is established by reading the stride selection above,
        NOT by diffing artifacts, since the guard now prevents building the col-major version.

        RETESTED 2026-08-14 (bug sweep).  STILL BROKEN, unchanged.  Probe: spec
        145/09-verify-autodiff-matmul-bmg with b-mat's :contiguous-term flipped to
        :col-major and nothing else touched, compiled --ir-target=spv --hardware-profile=bmg
        and disassembled with llvm-spirv -to-text.  All FOUR CooperativeMatrixLoadKHR
        instructions take MemoryLayout operand id 130, and

            4 Constant 20 130 0

        so id 130 is the constant ZERO = RowMajorKHR.  The col-major B operand is loaded
        row-major exactly as described.  Still nothing in the suite exercises this path, so
        it remains silent.  Reproducer left at put_temp_files_here/b035/ (probe.crisp,
        probe.spv, probe.spt) for whoever picks it up.

[x] 036 - matrix-multiply-tile-stride never resets the C-tile accumulator between output tiles,
          so any matmul LARGER THAN ONE OUTPUT TILE is silently wrong.

        FOUND 2026-07-30 during endeavor 145 (MMA autodiff) P8, which needs a multi-tile /
        multi-workgroup matmul.  PRE-EXISTING and unrelated to the AD work — reproduced with the
        SHIPPED spec `tests/spec/135-matrix-multiply-tile-stride/04-tiled-matmul-bmg.crisp`
        completely unmodified except for widening the harness dims.

        SYMPTOM (BMG, host-reference --mma-test): widen C from one 8x16 output tile to 8x32
        (two tiles) and the SECOND tile comes back doubled:

            C[0][16]=60 ref 30
            C[0][17]=60 ref 30
            C[0][18]=60 ref 30
            C[0][19]=60 ref 30
            MMA_WRONG

        Columns 0..15 (the first tile) are correct.

        MECHANISM (confirmed structurally, then by construction):
        %mmts-lower (src/analysis/control.lisp:3754) emits

            (tile-stride C <spec> (grid-y grid-x)
              (dotimes (grid-k (/ K k-step))
                <reduction-body>)
              <epilogue-body>)

        The register C-tile is initialised ONCE, by its `make-register-tile T (M N) INIT`
        binding OUTSIDE the tile-stride loop.  Nothing re-initialises it per output tile, so a
        workgroup that visits a second tile keeps the first tile's partial sums and adds the new
        tile's contribution on top.

        CONFIRMED BY CONSTRUCTION: the identical kernel hand-rolled as an explicit `tile-stride`
        with `(fill-tile C-tile 0.0)` as the first form of the tile body is MMA_CORRECT at 8x32.

        WHY IT WAS NEVER CAUGHT: every shipped matrix-multiply-tile-stride spec uses exactly ONE
        output tile (MMA-DIMS 8 16 16 on BMG / 16 8 16 on NVIDIA), so the tile-stride loop body
        executes once per workgroup and the missing reset is invisible.  The macro's whole
        purpose is striding over many output tiles, so this is the headline path.

        SUGGESTED FIX: have %mmts-lower emit a per-tile reset as the first form inside the
        tile-stride body, before the K-loop.  Two decisions worth making deliberately rather
        than in passing:
          1. WHAT VALUE.  0.0 is the correct additive identity for a matmul accumulator, but the
             user wrote `(make-register-tile T (M N) INIT)` — should the reset use INIT?  The
             macro does not currently see the binding.  (Endeavor 132's F3 accum-op API means a
             non-zero INIT is a plausible user intent, e.g. a bias.)
          2. THE SCRATCH C-TILE PATH.  fill-tile on a scratch/SLM tile is a workgroup-collective
             write and needs a sync-workgroup before the K-loop reads it; the register path does
             not.  The lowering handles both tile kinds through the same code.

        FIXED 2026-07-30 (endeavor 145).  %mmts-lower now emits a per-output-tile reset as the
        first form inside the tile-stride body, before the K-loop.  Both decisions above were
        resolved by evidence rather than preference:

          1. RESET VALUE = the tile's DECLARED INIT, not a hardcoded 0.0.  That makes multi-tile
             behave exactly like single-tile, which is what a bug fix should do; forcing 0.0
             would silently change semantics for a non-zero init (endeavor 132's F3 accum-op API
             makes a bias-valued init a real use).  %mmts-register-dims-map now carries the INIT
             alongside the dims so the lowering can see it.

          2. REGISTER TILES ONLY — the scratch C-tile path is deliberately untouched.
             135/01-macro-envelope documents the contract in its own body: "The macro does NOT
             auto-reset a scratch C-tile -- the user owns init", and 135/02-matmul-grid-stride
             duly resets by hand with `(when (= grid-k 0) (fill-tile C-tile 0.0))`.  The measured
             bug was a REGISTER tile, whose init lives in a make-register-tile binding OUTSIDE
             the loop where the user cannot reach it per-tile.  That asymmetry is the whole
             reason the register path needs the macro to own the reset and the scratch path does
             not.  (An earlier cut auto-reset both; it contradicted the documented design AND
             broke 135/01 / 02 / 10 under --differentiate.)

        REGRESSION SPEC: tests/spec/135-matrix-multiply-tile-stride/11-multi-tile-matmul-bmg.crisp
        — 04-tiled-matmul-bmg with C widened to 8x32 so the tile-stride body runs twice.  It is
        the smallest kernel that executes the loop more than once, which is precisely what no
        shipped spec did.

[x] 037 - A backward kernel does not re-stage SLM tiles, so any gradient needing a staged
          tile's PRIMAL VALUES is silently ZERO.

        FOUND 2026-07-31 (endeavor 145 closing review, prompted by Chris asking why 135/01 was
        marked non-differentiable).  PRE-EXISTING and unrelated to MMA.

        SYMPTOM: a scalar tiled matmul differentiates and RUNS, but every input gradient comes
        back 0.0 while the finite difference is correct:

            FAIL: A: analytical=0.0  numerical=0.059999973
            FAIL: B: analytical=0.0  numerical=0.23999998

        MINIMAL REPRO (no MMA, no tile-stride macro, 4x4):

            (let ((A-tile (make-scratch-matrix float (4 4)))
                  (B-tile (make-scratch-matrix float (4 4)))
                  (C-tile (make-scratch-matrix float (4 4))))
              (load-tile-at A A-tile (0 0))
              (load-tile-at B B-tile (0 0))
              (dotimes (i 4) (dotimes (j 4) (dotimes (kk 4)
                (set! (~ C-tile i j)
                      (+ (~ C-tile i j) (* (~ A-tile i kk) (~ B-tile kk j)))))))
              (store-tile-at C-tile C (0 0)))

        BISECTED — these all PASS, which is what isolates it:
          - tile -> tile scalar OVERWRITE       (set! (~ C i j) (* (~ A i j) 2.0))     -> 2.0 exact
          - tile -> tile scalar ACCUMULATE      (set! (~ C i j) (+ (~ C i j) (* .. 2.0))) -> 2.0 exact
          - THREE nested loops, ONE tile operand (* (~ A-tile i kk) 2.0)                -> 8.0 exact
          - TWO tile operands (the repro above)                                          -> 0.0  WRONG

        ROOT CAUSE: %generate-backward-kernel-ast replays the forward's BINDINGS
        (`forward-bindings`) but NOT its STATEMENTS.  `make-scratch-matrix` is a binding, so the
        tiles exist in the backward — but `load-tile-at`, which FILLS them, is a statement and is
        never replayed.  The staged tiles are therefore EMPTY (zero) in the backward.  The
        emitted chain rule is textually correct:

            (SET! %T31_ADJ (+ %T31_ADJ (* %T32 %T33_ADJ)))     ; dA += B * dOut
            (SET! %T32_ADJ (+ %T32_ADJ (* %T31 %T33_ADJ)))     ; dB += A * dOut

        but %T31 / %T32 are replayed as `(~ A-TILE I KK)` / `(~ B-TILE KK J)` — reads of empty
        tiles — so both products are zero.  It only shows up when a gradient needs the OTHER
        operand's primal value: with a constant multiplier (the passing cases above) no primal
        is required, which is exactly why every existing AD-over-tiles spec passes.

        Endeavor 145's MMA path does not hit this because its VJP was written to read the
        ORIGINAL GLOBAL operands at their load-tile-at origins rather than the staged tiles —
        a workaround adopted there for this very reason.  The scalar path has no equivalent.

        SUGGESTED FIX: replay the forward's tile-STAGING statements at the head of the backward
        (the standard "recompute primals" step of reverse-mode AD), or generalize the 145 trick
        and have the `~`-backward resolve a staged tile read back to its global source.  The
        first is more general; the second is cheaper and already proven in the MMA VJP.

        FIXED (staged-tile case) 2026-08-01, via the SECOND option above.  A replayed primal
        `(~ A-TILE i k)` is now rewritten to read the ORIGINAL GLOBAL source at the staging
        origin, `(~ A (+ oy i) (+ ox k))`, generalising what endeavor 145's MMA VJP already did.
        Chosen over replaying the staging statements because it has the SAME coverage while
        costing no extra SLM traffic, needing no barriers in the backward, and leaving the walk's
        loop structure untouched.  Implemented in %gfw-process-let (loop-nested primals) and in
        the top-level forward-bindings replay.

        VERIFIED NUMERICALLY, not just by compiling — that distinction is the whole point of this
        bug.  tests/spec/145-mma-autodiff/14-scratch-tile-matmul-vjp.crisp:
            PASS (A: analytical=0.06  numerical=0.059999973  diff=2.6e-8)
        135/01, 135/02 and 135/10 are now un-skipped.

        STILL OPEN — a tile filled by COMPUTATION has no global source, so its primal remains
        unrecoverable:
            (set! (~ T-tile i j) (* (~ A-tile i j) 3.0))       ; T-tile is computed
            (set! (~ C-tile i j) (* (~ T-tile i j) (~ A-tile i j)))  ; dA needs T's primal
        That case now ERRORS with an actionable message naming the tile, instead of silently
        returning zero — which was the actual damage this bug did.  A pure accumulator whose old
        value is never consumed as a VALUE (an ordinary C-tile) correctly does NOT error; the
        check tests whether the backward really uses the primal.  Closing this properly needs
        genuine primal recomputation / checkpointing, which is its own design.

        CLOSED 2026-08-13 (endeavour 149) — that "own design" got built: PRIMAL REPLAY, the
        recomputation half of the suggested fix above.  The statements that fill a hand-staged
        tile are now re-run in the backward, at the scope that contains both the fill and the
        consumer, so the tile holds its primal and nothing needs inverting.  Source recovery
        (the 2026-08-01 fix) still wins when a load-tile-at source exists — it costs no SLM
        traffic — and replay is the fallback when there is none.

        The "STILL OPEN" case above is now covered: a tile filled by COMPUTATION is replayed by
        re-running the computation.  tests/spec/149-ad-primal-replay/04 is exactly that shape,
        A-tile = A*A, and gradient-checks on BMG at 6.0 against a finite difference of 6.0.

        VERIFIED NUMERICALLY five ways on BMG, all diff=0.0: hand-staged (01), through a
        non-invertible permutation (02), computed rather than copied (04), re-staged per loop
        iteration (05), and across subgroups with a replayed barrier (06).

        TWO REFUSALS REPLACE THE OLD ONE, both naming what to fix: staging that also WRITES
        observable memory would double the write (149/03), and staging that READS an &out
        parameter would recompute from a buffer the backward cannot vouch for (149/07).  The
        original "no statement fills this tile" refusal survives for tiles nothing can rebuild.

[x] 038 - A VOID sub-function call is silently DROPPED by the AD walk, so no gradient flows
          through it.

        HEADER CORRECTED 2026-08-14 (bug sweep).  The body below has said "CLOSED 2026-08-01"
        since the fix landed; only the checkbox was left stale.  Re-verified today rather than
        taken on trust:
          145/17-void-subfn-vjp-bmg  PASS on BMG -- analytical=2.0 numerical=2.0 diff=0.0
          137/04-tma-sub-function    PASS -- SKIP-WITH[--differentiate] is gone, replaced by
                                     validate-ptx-tma-grad as the body describes.

        FOUND 2026-08-01 reviewing 137-mm-async-block for --differentiate clearance.

        SYMPTOM: tests/spec/137-mm-async-block/04-tma-sub-function.crisp COMPILES under
        --differentiate (with its own flags) but the generated backward kernel performs ZERO
        global writes — it produces no gradient at all.  Its siblings are fine: 03 (kernel does
        the TMA itself) emits 1 gradient write and 05 emits 2; only the SUB-FUNCTION variant is
        empty.

        MECHANISM (from the flat-anf the walk receives):

            (TILE  (MAKE-SCRATCH-MATRIX FLOAT (4 4)))
            (STAGE A TILE)                              <- void sub-function call, a STATEMENT
            (STORE-TILE-AT TILE C (...))

        `(STAGE A TILE)` has length 3 with an all-symbol BUTLAST, so generate-backward-walk's
        MULTI-VALUE BINDING clause claims it: it reads STAGE and A as bound variables and TILE as
        the producing expression.  TILE is a symbol rather than a cons, so that clause's body
        never executes and the form is silently dropped.  Exactly the structural ambiguity that
        caused the endeavor-145 P1 replay bug — a statement and a multi-value binding are
        indistinguishable by shape after ANF.

        Note there IS already a clause for a void FOREIGN call (endeavor 123), added for the same
        reason; ordinary differentiable sub-functions never got one.

        WHAT A FIX NEEDS — two parts, and the second is the substantial one:
          1. A walk clause that recognises `(f arg ...)` as a VOID call when f is in
             *differentiable-functions*, mirroring the existing foreign-void clause, and emits
             the call to f's _GRAD companion.  Must be ordered BEFORE the multi-value-binding
             clause, which currently swallows it.
          2. `stage`'s gradient contribution is a MUTATED TILE PARAM: it fills `tile` from `src`.
             The sub-function AD convention passes handle contributions as extra `&out`
             grad-handles, so `stage_GRAD` has to accept `tile`'s adjoint and scatter it into
             `src`'s gradient — the same operation %load-tile-at-bwd performs, but crossing the
             call boundary.  Whether the existing _GRAD generation already emits that for a
             staging body is unverified.

        PROGRESS 2026-08-01 — the bug has THREE layers, not one.  Reproduced locally with a
        plain void sub-function (no TMA, no sm_90a), so it is general rather than a 137 quirk:

            (def-function scale_into (src &out dst) ... (set! (~ dst i j) (* (~ src i j) 2.0)) ...)
            (def-kernel k (A &out C) (scale_into A C))
            -> analytical=0.0, finite difference=2.0

          LAYER 1 — the missing walk clause.  FIXED.  A void differentiable sub-function call is
          now recognised before the multi-value-binding clause that used to swallow it, mirroring
          endeavor 123's void-FOREIGN clause.  Verified firing.  Suites stay green (944/944 both
          ways, 253 unit, 211 negative), so the clause is safe to keep even though the layers
          below still block the end-to-end gradient.

          LAYER 2 — TYPE ALIASES make a sub-function INVISIBLE to AD.  This is broader than 038
          and probably deserves its own number.  %crisp-tensor-param-type-p recognises the list
          form `(matrix float ...)` and mangled `TENSOR_*` symbols, but NOT a user alias from
          `def-type` — despite its docstring claiming "plain symbol naming a registered tensor
          type".  So with

              (def-type mat-t (matrix float ...))
              (def-function f (src &out dst) (declare #'(mat-t &out mat-t => ulong)) ...)

          %has-tensor-diff-param-p returns NIL, %generate-backward-function-ast bails at its
          `(zerop n-float-params)` guard, and NO _GRAD companion is generated at all — silently.
          Substituting the inline `(matrix float ...)` type makes the companion appear
          (`AUTODIFF: Generating _GRAD companion SCALE_INTO_GRAD ... n-tensor=2`).  Note
          %is-tensor-alias already exists in the same file and resolves exactly this.
          BOTH 137/04's `stage` and its `mat-t` / `tile-t` params are declared via aliases.

          LAYER 3 — emission still produces nothing.  With the inline types the companion exists
          AND the layer-1 clause fires, yet the assembled backward is `(LET ((A_ADJ 0.0)))` —
          empty.  %emit-sub-fn-backward's tensor-only branch should emit
          `(SCALE_INTO_GRAD A C A_GRAD C_GRAD)`.  Suspect the registration is overwritten between
          passes (Crisp is multi-pass; *differentiable-functions* is written both by
          %register-hof-differentiable-function and by the companion generator), so the `info`
          the walk reads may lack :tensor-param-indices.  NOT yet confirmed.

        RESOLVED 2026-08-01 (the AD half) — by INLINING instead of repairing the companion.

        Endeavor 111 Phase 1c had already put the AD splice in the right place: load-tile-at ->
        %load-tile-at-bwd, store-tile-at -> %store-tile-at-bwd.  The kernel's `store-tile` was
        already producing its backward edge.  The ONLY missing edge was the `load-tile` INSIDE
        the sub-function, which the walk never saw.  So the backward now inlines the callee's
        body at the call site (substitute actuals for formals, ANF, flatten) and walks it with
        the ORDINARY STATEMENT walker.  Every per-construct rule then applies inside a
        sub-function exactly as in a kernel, for free and for all of them.

        This dissolves layers 2 and 3 rather than fixing them: both are properties of the _GRAD
        companion path, which inlining does not use.  The companion is KEPT as the fallback —
        still the right lowering for scalar math sub-functions, and MANDATORY for FFI, where
        there is no body to inline.

        A FOURTH layer surfaced during the fix and is worth recording, because it is the same
        mistake in yet another costume.  %generate-backward-companion-ast-body rejects a callee
        that writes through a tensor parameter:

            Cannot differentiate function SCALE_INTO: it mutates parameter DST via cell write.
            This function is not valid in a differentiable kernel.  Unregistering.

        — and the UNREGISTERING then hid the call from the walk again.  The message overstates
        its case: writing through a tensor param is what a staging or fill sub-function is FOR,
        and it is not a problem for the derivative, only for a lowering that threads gradients
        through return values and &out grad-handles.  Inlining handles it natively: after
        substitution it is `(set! (~ C i j) ...)` on the caller's symbol.  So inlinability is now
        keyed on the RETAINED BODY, not on *differentiable-functions* — a failed companion must
        not veto the more expressive lowering.

        Layer 2 (%crisp-tensor-param-type-p not resolving `def-type` aliases) was fixed anyway:
        it is real on its own, since scalar sub-functions do still use companions.

        MEASURED: the analytical gradient is now CORRECT — 2.0, against a hand-derived 2.0 — on
        a locally-runnable analogue of 137/04 (spec 145/17).  Suites stay green: 944/944 both
        ways, 253 unit, 211 negative.

        STILL BLOCKED, on BUG 039 rather than on AD.  145/17's FINITE DIFFERENCE reads 0.0
        because the FORWARD kernel is wrong: 2-D indexing inside a sub-function silently drops
        the second index (see 039).  The analytical side is unaffected because the inlined body
        is differentiated in the CALLER's frame, where the tensors carry mangled types and take
        the correct 2-D path.  So 038's own machinery is done and verified as far as it can be.

        CLOSED 2026-08-01 once 039 was fixed.  145/17 now passes end to end on BMG:
        analytical 2.0, numerical 2.0, diff 0.0.  137/04's SKIP-WITH[--differentiate] is removed
        and replaced by a validator, validate-ptx-tma-grad, which asserts the backward contains
        the gradient scatter (ld.shared feeding atom.global.add.f32) and that the forward TMA
        copy survived.  That evidence is STRUCTURAL and is labelled as such in the spec: 137/04
        cannot be gradient-checked numerically anywhere (VERIFY-AUTODIFF has only :l0/:opencl so
        it cannot drive a PTX backward, and the kernel has no SPV lowering at all).  The
        MECHANISM is proven numerically by 145/17; the validator only guards against the
        backward silently going empty again, which is how this hid for a whole endeavor.
        Verified to have teeth: stubbing the inline path out makes 137/04 fail.

[x] 039 - 2-D (and N-D) tensor indexing INSIDE a def-function silently drops all but the FIRST
        index when the parameter type is declared through a `def-type` ALIAS.  Not an AD bug:
        the wrong element is read and written in ORDINARY forward code, on hardware, with no
        error.  Found while fixing 038, 2026-08-01.

        REPRO — a sub-function that fills a 4x4 matrix writes only FOUR cells:

            (def-type mat-t (matrix float :address-space :global :align :compact
                                          :contiguous-term :row-major))
            (def-function fill_seven (src dst)
              (declare #'(mat-t mat-t => ulong))
              (dotimes (i 4) (dotimes (j 4) (set! (~ dst i j) 7.0)))
              (to-ulong 0))

        Read back on BMG: sum = 28.0, i.e. 4 cells, not 112.0 / 16 cells.  The identical body
        written directly in a KERNEL gives the correct 16.  Both loops are fine; the ADDRESS is
        wrong.  Emitted IR for the sub-function:

            %i7        = load i32, ptr %i            ; i only — j is never read
            %t_flat    = sext i32 %i7 to i64
            %t_byte    = mul i64 %t_flat, sizeof(float)
            %t_ptr     = getelementptr ... i64 %t_byte
            store float 7.0, ptr addrspace(1) %t_ptr

        so `(~ dst i j)` means `dst[i]`.  The same expression in a kernel emits the proper
        Horner form (mul by the row extent, then add j).

        ROOT CAUSE.  analyze-aref-expression (src/analysis/structs.lisp:405) dispatches on
        (%get-tensor-arity array-type).  %get-tensor-arity (:250) recognises the list form
        `(tensor elem N ...)` and mangled `TENSOR_*` symbols, but NOT a `def-type` alias, so it
        returns NIL and the analyzer falls through to the "Cell / array path: single index",
        which uses only the first index and DISCARDS the rest.  Confirmed by the debug log: a
        kernel logs `AREF compact path (no offset): A (N=2)`, the sub-function logs nothing.
        %get-tensor-align (:290) has the identical hole.

        Why sub-functions specifically: kernel parameters are exploded and reassembled, so their
        semantic type is the mangled `TENSOR_*` symbol; a sub-function parameter keeps whatever
        the declare said, i.e. the alias.

        Note the failure is silent ONLY because arity is UNKNOWN — line 414 already errors on a
        known-but-mismatched arity.  A tightened version of that check would have caught this at
        compile time.

        FIX DIRECTION (not yet applied — wider blast radius than the AD overlay, wants review).
        `canonicalize-type-specifier` (src/types/validation.lisp:318) already resolves aliases
        and handles CELL/VECTOR/MATRIX/TENSOR, so the surgical change is to canonicalize the
        symbol case in %get-tensor-arity and %get-tensor-align before giving up.  The
        alternative — canonicalising parameter types once at declaration, so sub-function params
        carry the same mangled type kernels do — is more invasive but would close the whole
        FAMILY of these holes at once.  This is the THIRD alias hole found in two days
        (%crisp-tensor-param-type-p was the AD one), which argues for the second option.

        SCOPE: any def-function taking an aliased multi-dimensional tensor and indexing it with
        `~`.  Aliases are the documented style and are used throughout tests/spec, so this is
        likely reachable from well beyond 137/04.

        FIXED 2026-08-01.  Two changes, because the fix and the failure MODE are separate
        problems:

          1. %get-tensor-arity and %get-tensor-align now resolve aliases, via
             canonicalize-type-specifier — which already resolves def-type aliases and
             re-mangles, and whose output %get-tensor-arity already understood.  Guarded with
             ignore-errors and non-recursive: a type we cannot canonicalize simply has unknown
             arity, the same answer as before but now reached deliberately.

             NOT by canonicalising parameter types once at declaration, which was the other
             candidate and the one first proposed.  The emitted symbol for the repro is
             `fill_seven_mat_t_mat_t`: the ALIAS NAME is load-bearing for name mangling and
             overload resolution, so normalising param types at the declaration would change
             mangled names.  The alias must survive; only the QUERIES about it need to see
             through it.

          2. analyze-aref-expression's cell / single-index fall-through now ERRORS when handed
             more than one index, naming the type.  Silence here is not incidental — it is the
             whole reason 039 reached hardware, and this is the THIRD time this exact path has
             bitten (endeavor 138 fixed it for compound tensor targets; see the comment above
             `target-form`).  A cell or 1-D array never takes two subscripts, so this is always a
             real error.  Any future member of the family now fails at COMPILE time instead of
             computing a plausible wrong answer.

        VERIFIED: the sub-function's IR now emits the same Horner form as a kernel
        (`mul` by the row extent, then `add j`); 145/17 passes numerically end to end; suites
        944/944 both ways, 253 unit, 211 negative.

[x] 040 - MMA reading from a RING SLOT computes the WRONG RESULT on Intel/BMG.  Forward only —
        no autodiff involved.  Found 2026-08-02 while trying to build a numeric proof for ring
        gradients; reproduced at HEAD with no AD change in play, so it is pre-existing.

        REPRO — spec 09's kernel with its two staged tiles replaced by ring slots, nothing else
        changed:

            (let ((A-ring (make-scratch-matrix-ring float (8 16)  :ring-count 2))
                  (B-ring (make-scratch-matrix-ring float (16 16) :ring-count 2))
                  (C-tile (make-register-tile float (8 16) 0.0)))
              (load-tile-at A (ring-get A-ring (to-ulong 0)) (0 0))
              (load-tile-at B (ring-get B-ring (to-ulong 0)) (0 0))
              (sync-workgroup)
              (mma-accumulate-via-tile (8 16 8) C-tile
                                       (ring-get A-ring (to-ulong 0))
                                       (ring-get B-ring (to-ulong 0)))
              (store-tile C-tile C (0 0)))

        On BMG via TEST-HOIST[L0] / validate-l0-mma-run:

            C[0][0]=11 ref 30   C[0][1]=18 ref 30   C[0][2]=10 ref 30   C[0][3]=11 ref 30
            MMA_WRONG

        The identical kernel with plain `make-scratch-matrix` tiles is MMA_CORRECT (spec 09), and
        ring STAGING without MMA is correct (145/18 gradient-checks exactly, which requires a
        correct forward).  So the defect is specific to an MMA operand that is a ring VIEW.  The
        wrong values are not garbage — they are small and plausible — which suggests the operand
        is being read at a wrong offset or with a wrong row stride rather than from unwritten
        memory.  A ring slot is a view with a non-zero base offset into rank+1 scratch, and the
        fragment loads may be ignoring that offset (or the slot stride) when building their
        addresses.  UNVERIFIED — that is the first thing to check.

        WHY NOTHING CAUGHT IT: no spec combined a ring with MMA on SPIR-V.  138/05 does exactly
        that but is PTX-only, and 138/06 records that :linear rings are not implemented on SPIR-V
        at all, so the Intel path was never exercised.  The NVIDIA side is metal-verified
        (138/04 MMA_CORRECT on H100), so this may well be Intel-specific.

        BLOCKS: 145/19, and therefore the numeric proof for ring-pipelined gradients, and
        therefore un-skipping 138/04 and 138/05 under --differentiate.

        RETESTED 2026-08-14 (bug sweep).  STILL BROKEN, and the numbers are BYTE-IDENTICAL
        to the ones recorded above -- C[0][0]=11, C[0][1]=18, C[0][2]=10, C[0][3]=11 against
        a reference of 30, MMA_WRONG.  Measured with a throwaway forward-only spec (the repro
        kernel above + MMA-DIMS: 8 16 16 + TEST-HOIST[L0]: validate-l0-mma-run), deleted after
        measuring; recreate it in ten seconds from the repro block above.

        FIXED 2026-08-14.  It was NOT an addressing bug, and the base offset was never the
        problem -- the theory below is wrong and is left in place only because the reasoning is
        instructive.

        ROOT CAUSE: the operand's K EXTENT was not compile-time resolvable through a `ring-get`,
        so %MMA-K-STEPS took its documented fallback of ONE native K-step and the MMA contracted
        over K=0..7 of 0..15.  It computed HALF the dot product.  The entry's own observation --
        "the wrong values are not garbage, they are small and plausible" -- was the clue, and
        pointed away from the addressing theory the entry then adopted.

        MEASURED, by wrapping %MMA-OPERAND-EXTENT / %MMA-K-STEPS and compiling both kernels:

            plain scratch tiles   A cols=16  B rows=16  -> 2 K-steps  (4 coop loads emitted)
            ring slots            A cols=NIL B rows=NIL -> 1 K-step   (2 coop loads emitted)

        This is the SAME silent-data-drop endeavour 145 P3a exists to prevent; P3a covered
        MAKE-SCRATCH-MATRIX and rings were never covered.  TWO gaps, both required:
          1. %MMA-SCRATCH-TILE-DIMS-FROM-BINDINGS matched only "MAKE-SCRATCH-MATRIX", so a
             make-scratch-matrix-ring binding recorded nothing.
          2. %MMA-OPERAND-EXTENT's scratch arm required (symbolp ref), but a ring operand is
             the FORM (ring-get RING SLOT).
        Fix (overlays/, belongs in src/mma.lisp) records the ring's PER-SLOT shape and unwraps
        `ring-get` before the lookup.  The SLOT INDEX is deliberately not inspected: every slot
        has the same shape, and SLM -- unlike the GRF -- is runtime-indexable, so demanding a
        constant slot would reject legitimate pipelined kernels.

        NOT INTEL-SPECIFIC, contrary to the guess below.  This is analyzer code shared by SPV and
        PTX.  NVIDIA escaped it only because 138/04 stages Kt = K_n = 8 -- exactly one native
        K-step -- so the fallback was accidentally correct there.

        SPECS: 138-pipeline-ring/07-ring-mma-operand-bmg (slot 0) and
        08-ring-mma-nonzero-slot-bmg (slot 1), both MMA_CORRECT on metal.  Spec 08 exists
        because slot 0 sits at base offset ZERO and therefore could not test the offset claim
        at all; slot 1 does, and it passes -- so the offset IS honoured.  Teeth are real, not
        hypothetical: spec 07's kernel is byte-for-byte the repro that reported C[0][0]=11
        against ref 30 before the fix.

        THE "BLOCKS" LINE BELOW IS WRONG, and this is the part to carry forward: fixing 040 does
        NOT unblock 145/19.  With its skip lifted it still reports analytical=84.32 against an
        expected 1.2 -- the SAME numbers as before the fix, which moved neither.  Its finite
        difference perturbs A[1,0], which lies entirely inside K-step 0, so that measurement was
        always blind to 040's truncation.  145/19 is blocked by a separate BACKWARD defect, now
        filed as BUG 044, and its skip has been re-pointed there.

        ONE NEW DATA POINT, worth having before anyone starts: the defect is NOT uniform
        across kernels.  With 145/19's SKIP-WITH[--differentiate] temporarily lifted, its
        FINITE DIFFERENCE now reads 1.1992 -- i.e. essentially the expected 1.2, so THAT
        kernel's forward responds correctly to the perturbation -- while its analytical side
        reads 84.32.  That is the opposite of what this entry predicts ("the finite difference
        reads 0.0").  Meanwhile the plain forward probe above is still MMA_WRONG.  So ring-slot
        MMA is wrong in some shapes/access patterns and right in others, which fits the
        "wrong offset or wrong row stride" theory better than "reads unwritten memory".
        Do NOT read the 84.32 as a second bug yet -- an analytical number sitting on top of a
        forward we know to be unreliable proves nothing on its own.

[x] 041 - An AD-minted `<tile>_ADJ` SCRATCH tile was never zero-initialised, so the backward
        accumulated gradients on top of whatever was already in local/shared memory.

        FOUND BY: endeavor 147's CUDA VERIFY-AUTODIFF, spec 147/05-cuda-scratch-tile, on an
        H100.  Forward is C[i] = F*A[i] staged through an SLM tile, so df/dA[k] = F.  For
        F = 2 / 3 / 5 the backward returned 10.0 / 21.0 / 55.0 while the finite difference
        correctly returned 2 / 3 / 5.  Those are exactly (F*A[1] + 1) * F — the adjoint tile
        began life holding the FORWARD launch's leftover `F*A`.  Confirmed in the emitted PTX:
        the only `st.shared …, 0` in the module sits in the FORWARD entry (load-tile-at's
        out-of-bounds identity fill); the backward entry had no zero-store to shared at all.

        WHY IT WAS A REAL BUG AND NOT A RUNNER ARTEFACT: no API — OpenCL, Level Zero or CUDA —
        guarantees local/shared memory arrives zeroed, so generated code must not assume it.
        The intent was already explicit for the REGISTER case: %mma-ad-adj-init gives a
        register-tile adjoint an explicit 0.0 init, with the docstring "an adjoint always
        starts at zero".  Scratch adjoints never got the same treatment because make-scratch-*
        takes no init argument, so the zeroing has to be a body form.

        WHY NOTHING CAUGHT IT: on Intel each L0 kernel argument gets its own fresh SLM
        allocation, which happens to read as zero — every staged-tile AD spec since 111 has
        been passing on masked-undefined behaviour.  Under CUDA there is ONE dynamic shared
        window per block, reused across launches, and the forward's tile lands at exactly the
        offset the backward's `_ADJ` tile is handed, so the residue falls precisely on the
        adjoint.  This is the first defect found purely by having a second vendor's runtime.

        NO HOST-SIDE FIX EXISTS, which is worth recording because it is the first thing
        anyone will ask.  Shared memory has no host-visible address; the launch APIs expose
        only a byte SIZE (cuLaunchKernel's sharedMemBytes; clSetKernelArg /
        zeKernelSetArgumentValue with a null pointer), and the allocation is per-BLOCK.  Even
        a hypothetical zero-at-launch would be insufficient: once a grid has more blocks than
        fit resident, block N+1 inherits block N's shared memory WITHIN THE SAME LAUNCH.  Only
        the kernel runs per block, so only the kernel can fix it.  (The one place the
        ecosystem does offer a knob is Vulkan's shaderZeroInitializeWorkgroupMemory, which
        does not reach the OpenCL/L0 compute path or CUDA.)

        FIXED, with the UNIFORM rule rather than a narrow one: **the compiler zeroes what the
        compiler allocates, in the kernel the compiler wrote.**  %ad-backward-slm-zero-forms
        emits `(fill-tile <obj> 0.0)` for EVERY SLM scratch object bound in a BACKWARD
        kernel's let — not only the minted `_ADJ` ones — plus a `set!` for a scratch cell,
        followed by one sync-workgroup.  Injected at BOTH allocation sites: %gfw-process-let
        for a nested let, and generate-backward-walk's outer let for the ANF-lifted case
        (which is the one 147/05 actually exercises — fixing only the nested site changed
        nothing).

        The narrow rule ("zero what is read before it is fully written") is also correct, but
        it obliges every future allocation to be classified correctly forever, and BUG 041 IS
        that obligation silently going unmet since endeavor 111.  The uniform rule is
        checkable in one place and costs a workgroup-strided write pass plus one barrier
        against a backward that does MMA, primal replay and atomic scatter to global.
        Narrowing a correct baseline later is a safe optimisation; widening a wrong one is
        this bug.  FORWARD kernels are untouched — a forward tile is user-visible, the user
        owns accumulator resets there via fill-tile (135's C-tile contract, BUG 036), and a
        blanket zero pass would land on the matmul hot path.

        RINGS: no special work was needed, and an earlier note here claiming a "ring gap"
        was WRONG.  By the time the adjoint allocator runs, a ring has been canonicalised to
        a rank-(1+N) `make-scratch-tensor` — measured, from the emitted backward AST:

            (LET ((TILES_ADJ (MAKE-SCRATCH-TENSOR FLOAT 3 (2 4 4))) (A_ADJ 0.0))
              (FILL-TILE TILES_ADJ 0.0)
              (SYNC-WORKGROUP)
              ...)

        so `fill-tile` already named it and one pass already cleared every slot.  The ring
        constructor names are in the whitelist anyway, as belt-and-braces against a future
        path that reaches the allocator without canonicalising.

        The constructor list is a WHITELIST so that async barriers (mbarrier objects, not
        tensors) and register tiles (GRF; already 0.0-initialised by %mma-ad-adj-init, and no
        whole-tile symbol survives %explode-register-tiles) are never filled, and so a newly
        added allocator fails closed rather than being silently swallowed.

        fill-tile is reused rather than reinvented: it is already the sanctioned
        workgroup-collective tile clear and inserts no barrier of its own.

        VERIFIED: the tile case gradient-checked on an H100 (147/05: 10.0 -> 2.0), plus
        972/972 Intel/BMG and H100 under `--differentiate`, 211/211 negative and 253/253 unit
        on the narrow (_ADJ-only) cut; the uniform cut re-verified on Intel afterwards.  Ring
        zeroing is confirmed at the AST and PTX level (see the LET above); 147/08-cuda-ring-adjoint
        is the numeric check for it and has NOT yet run on metal — the pod was released first,
        and Intel cannot falsify this defect because it is invisible there.  Run 147/08 early
        on the next Hopper session.

[x] 042 - The full `--single-pass` spec phase CRASHES on a `TEST-WITH[--metadata]` spec.

        REPRO (deterministic, on a clean directory):
            sbcl --script tests/run-specs.lisp --use-binary --single-pass --filter=aliases

            0: (PROBE-FILE (#P".../01-aliases_address-space~.metacrisp"
                            #P".../01-aliases_die.metacrisp"
                            #P".../01-aliases_make-cell%dispatch.metacrisp" ...))
            unhandled condition in --disable-debugger mode, quitting

        CAUSE: under --single-pass the compiler emits ONE .metacrisp per function rather
        than one per module — 19 files for tests/spec/028-metadata/01-aliases.crisp.  The
        runner passes the whole wildcard `directory` result to the spec's validator, and
        `validate-01-aliases` (src/metadata.lisp:36) takes a single METADATA-PATH and calls
        PROBE-FILE on it, so it is handed a LIST and dies on the type check.  Not a memory
        fault and nothing to do with BUG 033 — a plain arity/shape mismatch between what the
        runner supplies and what the metadata validators expect.

        SCOPE: kills the whole `--single-pass` phase, so everything after 028-metadata in
        that phase is never run.  `run-all-tests.bat` runs this phase (line 49), so the local
        five-phase sweep cannot complete today.  The other four phases are unaffected:
        plain, --use-binary, --differentiate and (modulo 033 on Windows) --debug all
        complete.

        WHY IT STAYED HIDDEN: the metadata validators are only reached via
        TEST-WITH[--metadata], and nothing else in the suite combines that with
        --single-pass.  Found 2026-08-13 during endeavour 147's definition-of-done sweep,
        which was the first time the full --single-pass phase had been run end to end.

        NOT CAUSED BY 147, verified rather than assumed: `git diff 39d8d17 HEAD --
        tests/run-specs.lisp` touches nothing in the metadata-validator path, and the crash
        reproduces with a freshly cleaned spec directory.

        LIKELY FIX: have the validator caller pass one path (or have the metadata validators
        accept a list and validate each), and decide which is right — the per-function
        metacrisp fan-out under --single-pass may itself be the surprising half.

        FIXED 2026-08-14.  It was the fan-out, and the "LIKELY FIX" above was deliberately
        NOT taken: the validators and the runner were both already correct.

        ROOT CAUSE.  generate-metadata-for-file (src/metadata.lisp) chooses its kernel list as

            (if forms (extract-defined-kernels forms) (hash-table-keys *function-table*))

        and the no-FORMS arm treats EVERY FUNCTION as a kernel.  --single-pass is the only
        caller that reaches it, because main.lisp sets CAPTURED-FORMS only in its multi-pass
        branch (src/main.lisp, `(setf captured-forms forms)`), leaving it NIL otherwise.
        Measured on 028-metadata/01-aliases.crisp, which has exactly one kernel:

            multi-pass    1 metacrisp   (01-aliases_simple_kernel)
            single-pass  19 metacrisp   (+ 18 internals: _die, _make-cell%dispatch, _~parent~ ...)

        The crash was purely downstream of that: the runner passes a PATHNAME when one
        metacrisp exists and a LIST when several do (run-specs.lisp ~L1829), so the bogus
        fan-out handed a LIST to VALIDATE-01-ALIASES, which PROBE-FILEs its argument.

        WHY THE VALIDATORS WERE LEFT ALONE.  That runner convention is right and is already
        exercised: 028/12 and 028/14 are genuinely two-kernel specs, and their validators do
        take a list and find each file by name (metadata-val.lisp:65).  Only the fan-out was
        lying about how many kernels existed.  Teaching every single-kernel validator to
        accept a list would have hidden the real defect.

        THE FIX (overlays/crisp-compiler-overlay.lisp, belongs in src/metadata.lisp): the
        fallback now enumerates *COMPILED-KERNELS* -- the list the DEF-KERNEL macro itself
        maintains (src/macros.lisp) -- instead of *FUNCTION-TABLE*, filtered through a new
        %ONLY-FORWARD-KERNELS.  The filter is needed because *COMPILED-KERNELS* also holds
        the AD-minted K_GRAD twins under --differentiate, which the forms path never yields;
        unfiltered they each got an extra sidecar with an EMPTY :kernels section (the lookup
        is K_GRAD_GRAD, which does not exist).  It drops a name only when its own forward is
        in the same list, so a hypothetical user kernel FOO_GRAD with no FOO survives.

        VERIFIED: 19 -> 1 sidecar under --single-pass, multi-pass unchanged at 1, and the
        repro command above now reports 4/4 with VALIDATE-01-ALIASES PASS.

        STILL WANTED, and this is the better fix — capture the forms in main.lisp's
        --single-pass branch too, so BOTH modes read the kernel list off the actual source
        forms and neither depends on a session-global.  Not done here only because
        COMPILE-FILES lives in CRISP.MAIN, which has no overlay, and redefining a ~130-line
        function wholesale to change four lines is a poor trade; it wants a direct src patch.

        A TRAP FOR THE NEXT PERSON: when this crashed it died BEFORE the runner's cleanup, so
        it left its 19 stale .metacrisp files in tests/spec/028-metadata/.  The runner globs
        the directory, so those stale files reproduce the ORIGINAL crash against a FIXED
        compiler.  That is why the repro line above says "on a clean directory".  If a
        metadata fix looks like it did not take, `rm tests/spec/028-metadata/*.metacrisp`
        first -- they are untracked build artifacts, zero tracked files under tests/spec.

[ ] 043 - Under --single-pass --differentiate, a backward kernel's :physical-signature in the
        .metacrisp is the FORWARD kernel's, not the backward's.

        FOUND 2026-08-14, immediately behind the BUG 042 fix: with 042 repaired the
        --single-pass phase ran to completion for the first time (980/981), and this is the
        one failure it exposed.  PRE-EXISTING, not caused by the 042 fix -- verified rather
        than assumed, see below.

        REPRO:
            sbcl --script tests/run-specs.lisp --use-binary --single-pass --filter=03-record-at-boundary
            -> validate-record-grad-metadata: expected 14 physical-sig entries, got 5

        The same spec PASSES in multi-pass (`--use-binary` without `--single-pass`), so this
        is specific to the single-pass path.

        THE TELL — the two signatures in the SAME file disagree.  From the single-pass
        metacrisp for 050-differentiate-and-metadata/03-record-at-boundary:

            :physical-signature ((0 FLOAT) (1 FLOAT)
                                 (2 (C-POINTER ADDRESS-SPACE GLOBAL)) (3 ULONG) (4 ULONG))
            :declared-signature (... "c_grad" :range (5 7)
                                     "vp_x_grad" :range (8 10)
                                     "vp_y_grad" :range (11 13))

        The DECLARED signature is fully correct: six params, ranges running to 13, i.e. it
        knows about all 14 physical slots.  The PHYSICAL signature stops at 5 -- exactly the
        FORWARD kernel's parameter count (vp_x, vp_y, c_ptr, c_bytesize, c_offset).  So the
        backward's physical signature is never rebuilt; the forward's is served in its place.
        AD itself is fine here -- the _grad .spv is produced and the declared side is right.

        PRIME SUSPECT: --single-pass drives CRISP.COMPILER:COMPILE-TOPLEVEL-FORM per form and
        never calls COMPILE-MODULE (src/main.lisp), so whichever module-level pass registers
        the backward kernel's PHYSICAL signature does not run, while the declared-signature
        path (which AD writes directly) does.  UNVERIFIED -- that is the first thing to check.

        NOT CAUSED BY THE 042 FIX, verified: the 042 fix only selects WHICH kernels get a
        sidecar, never the CONTENT of one.  Confirmed empirically -- after adding
        %ONLY-FORWARD-KERNELS (which removed the spurious twin sidecar this spec was also
        emitting), the physical signature was re-measured and is STILL 5 entries.

        SCOPE: metadata only, and only under --single-pass --differentiate.  A hoist consuming
        such a metacrisp would build a launcher with 5 args for a 14-arg kernel, so it is not
        cosmetic -- but nothing does that today, since the hoist path does not use
        --single-pass.  One spec red in one phase.

[x] 044 - The RING-PIPELINED MMA BACKWARD computes the wrong gradient on BMG.
        FIXED 2026-09-06 (endeavour 163) — see the FIXED block at the end.

        FOUND 2026-08-14, immediately behind the BUG 040 fix.  Split out of 040 because it is
        demonstrably NOT the same defect: fixing 040 moved neither of 044's numbers.

        REPRO: lift the SKIP-WITH[--differentiate] on
        tests/spec/145-mma-autodiff/19-ring-pipelined-vjp-bmg.crisp and run

            sbcl --script tests/run-specs.lisp --differentiate --filter=19-ring-pipelined

            FAIL (FD vs analytical | atol=0.02):
              A: analytical=84.32  numerical=1.1992188  diff=83.12078

        The NUMERICAL column is right (expected 1.2), so the FORWARD is fine -- and that is now
        independently established rather than inferred: 138/07 and 138/08 run the same ring-slot
        MMA on metal at slot 0 and slot 1 and both report MMA_CORRECT.  The ANALYTICAL column is
        the wrong one, by a factor of roughly 70.

        WHY IT IS NOT 040, verified rather than assumed: both numbers are IDENTICAL before and
        after the 040 fix.  145/19's finite difference perturbs A[1,0], which lies entirely
        inside K-step 0, so it was always blind to 040's one-K-step truncation -- which is also
        why this spec could never have detected 040 in the first place, and why 040's claim to
        "BLOCK" it was wrong.

        NOT YET INVESTIGATED.  Some starting points, in the order I would try them:
          - 84.32 / 1.2 is about 70x, close to but not exactly the 64 or 128 you would expect
            from a whole tile or workgroup being double-counted; worth pinning down what the
            factor actually is before theorising, since an exact power of two would point at
            accumulation and a ragged one at addressing.
          - The prologue fills BOTH slots and the loop then refills the slot it just consumed,
            so a given slot is written more than once per kernel.  A backward that replays or
            accumulates per WRITE rather than per CONSUMED STAGE would over-count.  Endeavour
            149's primal replay is the obvious interaction to check.
          - Compare against 145/18 (ring STAGING gradients, no MMA), which gradient-checks
            exactly.  The difference between them isolates the MMA-plus-ring combination.

        BLOCKS: 145/19, and therefore the numeric proof for ring-pipelined gradients, and
        therefore un-skipping 138/04 and 138/05 under --differentiate.  (That inheritance is
        real; 040's version of it was not.)

[ ] 045 - `funcall` is not differentiable.  A DIRECT call to the same function is.

        FOUND 2026-08-14, during endeavour 150 (fused epilogue), while checking whether the
        machinery to differentiate a user-supplied activation existed at all.  It does — but
        only through the direct call form.

        REPRO.  Two kernels differing in ONE respect, both gradient-checked on BMG:

            (set! (~ C i) (funcall #'relu7 (~ A i)))   -> backward FAILS TO COMPILE:
                "Function FUNCALL is not differentiable.  Wrap the kernel in 'forward-only'
                 if differentiation is not needed, or ensure all called functions are
                 differentiable."

            (set! (~ C i) (relu7 (~ A i)))             -> PASS [l0]
                A: analytical=1.0 numerical=1.0 diff=0.0

        Probe kernels are in put_temp_files_here/150-vjp/ (scalar-relu.crisp is the failing
        form; the direct-call variant is the sed one-liner in the same directory).

        NOTE WHAT THE PASSING CASE PROVES, because it is more than it looks: the engine walks
        INTO the user function, differentiates through its `let` and its `if` kink, and mints
        the `_GRAD` twin itself —

            @relu7_float(float)                    ; forward
            @relu7_grad_float_float(float, float)  ; (primal, seed) -> d_primal

        So nothing about user-function AD is missing.  The gap is specifically that the walk
        has no rule for the INDIRECT call form.

        SCOPE — MEASURED, and NARROWER than first assumed.  The obvious worry is store-tile's
        `:transformF`, whose lowering builds a funcall (src/analysis/control.lisp:397-398).
        That worry is WRONG, and it was checked rather than reasoned about:

            tests/spec/111-load-and-store-tile/08-store-transformF.crisp   --differentiate: OK
            a float twin of it (put_temp_files_here/150-vjp/tf-float.crisp) --differentiate: OK

        Both compile clean, so the transformF path does not reach this wall.  WHY it does not
        is unestablished — do not record a cause here until someone looks.  (111/08 alone would
        have been weak evidence since its kernel is ulong and has no gradient path at all;
        the float twin is why the claim is stated as measured.)

        So the confirmed blast radius is: hand-written `funcall` in a differentiable data path.
        Whether any shipped spec does that is not known.

        DOES NOT BLOCK ENDEAVOUR 150.  map-elements! originally lowered its fused call through
        funcall and was changed to emit a DIRECT call, reading the name off the `#'FOO` it is
        handed (%map-elements-call).  Forward stayed 10/10 with byte-identical on-metal
        numbers.  That is a workaround for one form, not a fix for this bug.

        LIKELY FIX, offered as a STARTING POINT and not a diagnosis (see the 030-sweep lesson:
        three CAUSE lines in one sweep turned out wrong).  analyze-funcall-expression
        (src/analysis/control.lisp:1228) already resolves a `#'NAME` literal to a direct
        semantic-call — sub-case 2b, which even re-dispatches primitives by rewriting the form.
        If the AD walk sees the SOURCE form rather than that lowered node, the cheapest correct
        fix may be to normalise `(funcall #'NAME args...)` -> `(NAME args...)` before the walk,
        rather than to teach the walk about funcall.  Unverified.
[x] 046 - A LOCAL scratch CELL and a LOCAL scratch TENSOR were given the SAME shared-memory
        offset by the CUDA hoister, so they silently overwrote each other on the GPU.

        FOUND BY: endeavor 152's investigation into why a clustered kernel faulted.  Found
        incidentally -- it has nothing to do with clusters and has been live on `main` for as
        long as both features have coexisted.

        BUG 034 gave scratch TENSORS a running offset allocator (*cuda-shared-scratch-offset*)
        so they would not alias one another.  Cells were never added to it:
        %cuda-emit-cell-arg emitted `<name>_local_ptr = 0` unconditionally.  Every cell
        therefore sat at offset 0, directly on top of the first scratch tile.

        DEMONSTRATED ON AN H100.  Kernel loads a tile, writes a cell, stores the tile:

            BUFFER a: 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15
            BUFFER c: 99 1 2 3 4 5 6 7 99 1 2 3 4 5 6 7   <- element 0 of every tile clobbered

        WHY IT SURVIVED SO LONG: it is ORDERING-SENSITIVE and therefore invisible in the
        obvious test.  Put the cell write BEFORE the tile-stride loop and the tile load simply
        overwrites the cell -- output is perfectly correct.  Put it AFTER the store and the
        tile has already been banked out -- also correct.  Only a cell write INTERLEAVED with
        tile use exposes it, and no spec did that.  (The first version of the regression test
        written for this bug passed against the broken compiler for exactly this reason.)

        THE DEEPER CAUSE, and what the fix actually addresses: the hoister computed its
        shared-memory layout TWICE, independently -- compute-total-shared-bytes summed bytes
        for the launch parameter while the emitters assigned offsets.  Two computations of one
        number is what allowed them to disagree, and merely teaching the cell emitter to bump
        the counter would have left that structure in place to fail again.  Both now consult a
        single %cuda-shared-layout.

        Cells are laid out ABOVE the tensors rather than interleaved, so every existing
        kernel's tensor offsets are BYTE-IDENTICAL to before the fix -- verified.

        INTEL WAS NEVER AFFECTED: the L0 hoister gives each local tensor its own
        runtime-allocated SLM argument (zeKernelSetArgumentValue(..., bytes, nullptr)) instead
        of slicing one blob, so it has nothing to alias.

        FIX: overlays/hoist-cuda/crisp-hoist-cuda-overlay.lisp -- %cuda-local-param-bytes,
        %cuda-shared-layout, compute-total-shared-bytes, %cuda-emit-cell-arg, and an
        emit-kernel-args wrapper that seeds the cell offset.
        REGRESSION: tests/spec/074-scratch-tensor/05-cell-tensor-no-alias.crisp (metal, both
        vendors).  Verified failing before the fix and passing after, on an H100.

[x] 047 - A scratch CELL bound in a def-kernel `let` crashes the compiler under --differentiate.
        CLOSED 2026-10-13 (housekeeping review): fixed in src/autodiff.lisp -- %promote-scratch-init-for-ad handles MAKE-SCRATCH-CELL directly (its docstring cites 047).  The BUG 047 SKIP-WITH on 074-scratch-tensor/05-cell-tensor-no-alias was removed; that spec passes under --differentiate.

        FOUND BY: writing BUG 046's regression spec, which is the first spec to bind a
        make-scratch-cell inside a def-kernel let and then differentiate it.

        %promote-scratch-init-for-ad assumes a scratch initialiser is a TENSOR.  Handed
        (make-scratch-cell float) it constructs the incomplete type specifier (tensor float)
        and %expand-tensor-type-specifier signals CRISP-INCOMPLETE-TYPE-ERROR:

            2: (ERROR CRISP-INCOMPLETE-TYPE-ERROR :TYPE-SPEC (TENSOR FLOAT))
            3: (%EXPAND-TENSOR-TYPE-SPECIFIER TENSOR FLOAT NIL (TENSOR FLOAT))
            4: (%PROMOTE-SCRATCH-INIT-FOR-AD (MAKE-SCRATCH-CELL FLOAT))
            5: (GENERATE-BACKWARD-WALK ...)

        Unrelated to BUG 046 -- it fires in the AD walk, not the hoister.  The kernel is
        differentiable in principle (in the regression spec the cell is written and never read,
        so its adjoint is zero); the promoter simply has no cell case.

        CURRENTLY SKIPPED: tests/spec/074-scratch-tensor/05-cell-tensor-no-alias.crisp carries a
        SKIP-WITH[--differentiate] pointing here.  Remove it when this is fixed.

[ ] 048 - UNVERIFIED: a ring slot used as a TMA destination may violate the 128-byte
        alignment `cp.async.bulk.tensor` requires of its shared destination.

        FILED 2026-08-17 AND IMMEDIATELY CORRECTED.  The first version of this entry claimed the
        defect had been demonstrated by spec 152/11.  IT HAD NOT, and the reasoning was wrong in
        a way worth recording, because it is the same trap this endeavour has fallen into before.

        WHAT ACTUALLY HAPPENED.  152/11 reported `misaligned address` after endeavor 152's fix B.
        The real cause was in fix B itself: the `.extern .shared` window symbol was declared
        `.align 16`, so the CTA's window base -- and therefore ring slot 0 at base+0 -- was not
        128-byte aligned.  Declaring the symbol `.align 128` fixed it, and 152/11 now PASSES on
        an H100 with the expected buffer.  Nothing about ring slot stride was involved.

        HOW THE MISDIAGNOSIS HAPPENED: two variables were changed in a single step -- the symbol
        alignment AND the spec's tile shape (2 4)->(2 16) -- and the resulting pass was credited
        to the tile shape.  It was the alignment.  Change one thing at a time.

        AND 152/11 COULD NOT HAVE SHOWN IT ANYWAY.  Its C is 4x4 with a (2 4) tile, so the column
        axis has exactly ONE tile: `grid-x` is always 0 and `slot = (mod grid-x 2)` is always 0.
        The spec never reaches slot 1.

        WHAT REMAINS, AS A HYPOTHESIS AND NOT A FINDING.  The PTX ISA does require a
        `cp.async.bulk.tensor` shared destination to be 128-byte aligned, and Crisp packs ring
        slots at a stride of one tile's byte size with nothing checking that figure.  A 32-byte
        tile would put slot 1 at base+32, which is not 128-aligned.  So the concern is grounded
        in the ISA -- but it is UNDEMONSTRATED.

        ATTEMPTED AND FAILED TO REPRODUCE: reaching slot 1 needs more than one column tile, which
        with the harness's fixed 4-element dim extents needs a tile narrower than 4 floats; but
        TMA also requires the innermost box to be a multiple of 16 bytes, so a (2 2) float tile is
        rejected by the descriptor with `invalid argument` before any alignment check runs.  The
        two constraints exclude each other at this buffer size.

        TO CLOSE THIS: build a case with larger buffers (a hoist harness with dim extents > 4)
        where a TMA-legal tile still leaves a sub-128-byte slot stride.  If it faults, decide
        between padding slots to 128 and refusing at compile time.  If it does not, delete this
        entry.  Do NOT act on it before it is reproduced.

[x] 049 - A MULTICAST kernel CRASHES when the launch grid must be PADDED to fit its cluster.

        FOUND 2026-08-18 on an H100, running the full NVIDIA matmul suite.  chap4_cluster_multicast
        (cluster (2 2), :multicast true) reports `unspecified launch failure` at N=256 and produces
        no result; every larger size runs correctly.  chap3, the same kernel without a cluster,
        runs N=256 fine.

        THE MECHANISM WAS PREDICTED BEFORE IT WAS SEEN.  Endeavor 152 noted the open question days
        earlier: the CUDA hoist pads the grid up to a multiple of the cluster shape, and PADDED
        WORKGROUPS EXIT WITHOUT PARTICIPATING.  For an ordinary kernel that is what the docs say --
        "a small amount of wasted dispatch, not correctness".  For a MULTICAST kernel it is fatal:
        the padded workgroups are still members of a cluster, so a barrier that expects arrivals
        from the whole cluster never receives them, and a multicast addressed to the whole group
        writes into a workgroup that has already left.

        At N=256 with a 64x256 output tile the grid is 4x1.  A (2 2) cluster forces the second axis
        to be padded from 1 to 2, so HALF of every cluster is padding.

        DOCUMENTATION IS CURRENTLY WRONG: docs/topology.md describes grid padding as costing only
        wasted dispatch.  That sentence must be qualified -- it is false for any kernel with a
        cluster-scoped barrier or a multicast load.

        LIKELY FIXES, in increasing order of ambition:
          (a) REFUSE at compile time when a multicast/cluster-barrier kernel's grid could require
              padding, naming the offending size relationship.  Smallest, and honest.
          (b) Have padded workgroups still participate in the cluster's barriers (arrive and
              leave) rather than exiting early.  Correct, but every barrier's arrival count then
              depends on how much padding a given launch has.
          (c) Choose the cluster shape per launch so the grid divides exactly.  That is the
              `:exact` strategy the hoist already refuses to pad for -- worth revisiting.

        DOES NOT BLOCK the endeavour's conclusion: chapter 4 is slower than chapter 3 at every
        size that runs, and 256 is far below where either kernel is interesting.

        FIXED 2026-08-18.  The compiler records `:cluster-reach` in the metacrisp when a module
        multicasts a load or declares a :mode :cluster barrier, and the CUDA hoist refuses to pad
        the grid of such a kernel -- treating it exactly like `:strategy :exact`, with a message
        naming the real constraint.  An `unspecified launch failure` becomes a refusal that says
        why.

        NOT A COMPILE-TIME REFUSAL, deliberately: the grid comes from `:derive-from C` and is only
        known at launch, so the check is emitted into the host code.

        THE FLAG IS MODULE-SCOPED and therefore conservative -- if any kernel in a module uses
        reach, every clustered kernel in it declines padding.  Precise per-kernel attribution
        would mean threading a flag through the whole analysis; over-refusing a kernel that gains
        nothing from its cluster anyway is the cheaper error, and it errs safely.

        BOTH SIDES ARE PINNED: spec 26-cluster-reach-refuses-padding asserts a multicast kernel's
        launcher REFUSES, and spec 04-cluster-size-on-metal (a cluster with no reach) still PADS.
        Verified: rung 04 emits no reach flag and keeps its padding arithmetic.

        STILL OPEN as the better long-term fix: let padded workgroups PARTICIPATE in the cluster's
        barriers rather than exiting, which would make padding safe instead of forbidden.  That
        needs the tile-stride trip count to be uniform across a cluster -- a real change.

[x] 050 - A MULTICAST load CRASHES at a narrow output tile (64x32), while the same tile without
        multicast runs fine.

        FOUND 2026-08-19 by the arithmetic-intensity probe.  `p_mc32` -- chapter 4's kernel with a
        64x32 output tile, cluster (2 1), B multicast only -- fails with `unspecified launch
        failure` at N=2048 and N=4096.  Its no-multicast control at the SAME tile runs correctly,
        and every wider multicast tile (64x64, 64x128, 64x256) runs correctly.  So it is the
        combination of multicast with this narrow shape.

        NOT BUG 049: grid divisibility is satisfied (2048/64 = 32 rows of tiles, 32 % 2 == 0), so
        no padding is required and the new refusal does not fire.

        PROBABLY NOT BUG 048 either: the B ring at this shape is 32x32 floats = 4096 bytes per
        slot, so slot 1 begins at a 128-byte aligned offset.

        WHAT IT COST: the lowest-arithmetic-intensity point of the probe (AI 10.7), which is the
        point that would best have separated the two competing explanations for why multicast
        helps at 64x128 -- lower arithmetic intensity versus higher occupancy.  Worth fixing for
        that reason alone if that question is ever pursued.

        FIXED 2026-08-19.  A CTA was RETURNING from a cluster kernel while its peers could still
        be multicasting into its shared memory.  CUDA requires a cluster sync before exit when
        distributed shared memory is in use; Crisp's fences were all emitted at BARRIER
        CONSTRUCTION -- i.e. in the prologue -- and there was none before `ret`.
        generate-function-body now emits one for any clustered PTX entry point.

        THE DIAGNOSIS TURNED ON A DETAIL WORTH REMEMBERING: under compute-sanitizer the kernel
        RAN CORRECTLY (MMA_CORRECT, 3985 GFLOPS) and failed only without it.  That is the
        signature of a RACE rather than a bad address -- the sanitizer's serialisation closes the
        window.  Checking that the kernel had actually run, rather than accepting "0 errors", is
        what turned a clean sanitizer report into evidence.

        THE SHAPE DEPENDENCE WAS THE OTHER CLUE: a narrow output tile means less work per
        workgroup, which widens the window in which one member finishes and exits while peers are
        still streaming.  That is why 64x32 failed while 64x64, 64x128 and 64x256 did not.

        VERIFIED: p_mc32 now runs MMA_CORRECT at 73.9 TFLOPS; chapter 3 (no cluster) emits zero
        cluster fences and is byte-unchanged; 1023/1023 both ways.

[ ] 051 prefetch-tile is DROPPED inside branches.  Sibling (when ...) forms each holding one
        prefetch-tile emit only ONE prefetch; a nested (if ...) chain emits ZERO.  Sibling whens
        holding load-tile are FINE (16/16), so this is specific to prefetch-tile -- the one
        statement that is void and yields no value.  CAUSE IS A HYPOTHESIS: the branching
        analyzers look value-oriented and discard a branch whose body yields nothing; same
        family as the crisp.compiler::cond quirk.
        Repro: put_temp_files_here/bug-051-repro/v1..v5 (deliberately NOT under tests/spec/ --
        the spec runner globs **/*.crisp and two of the five encode BUGGY output as expected).
        NOT a blocker for endeavour 158: the target kernel puts both prefetches inside ONE
        (when ...), which is the working v1 shape, and :warp-partitioned distributes
        BRANCH-FREE so the compiler never generates the sibling branches that trigger it.
        Latent defect in the pre-existing coordinate form; a user CAN hit it by hand.

[x] 052 CLOSED — NOT A BUG.  The wgmma no-swizzle (scatter) path is NOT implicated; all four
        failing probe arms had non-compiler causes.  Resolved 2026-09-01 WITHOUT a GPU, by
        auditing operand shapes across every wgmma kernel in the tree.

        WHAT THE FOUR ARMS ACTUALLY WERE.
          * The two SCATTER arms staged a TRANSPOSED B.  wgmma with transB=0 reads its SMEM B
            operand as (N K) -- K contiguous, i.e. B^T.  Both probes declared (K N):
                _probe_wgmma_bf16_scatter  shape (64 64 16)  B-tile (16 64)   want (64 16)
                _probe_wgmma_tf32_scatter  shape (64 64  8)  B-tile (16 64)   want (64  8)
            The tf32 arm -- the "control" whose failure at commit 3da5807a made the bug look
            pre-existing and conclusive -- is WORSE than that: its A-tile is (64 16), sized for a
            bf16 k16 slice, against a declared K of 8.  It was copy-pasted from the bf16 probe and
            the A-tile was never adjusted.  BOTH of its operands are malformed.  A kernel that is
            wrong is wrong at every commit, which is exactly the trap the downgrade note called.
          * The two SWZ arms failed on the FIXTURE, not the compiler: bench_harness.cu hardcoded
            CU_TENSOR_MAP_SWIZZLE_NONE while the kernel descriptor declared 128B.  Fixed
            2026-09-01; chapter 7 bf16 -- the same swizzle path -- now verifies bit-exact
            (max_abs_err 0) at all eight sizes 512..4096 on an H100 NVL.

        THE EVIDENCE THAT SETTLES IT.  Across all 27 wgmma-accumulate-via-tile call sites in
        tests/spec and benchmarks/matmul, the split is perfect and has no exceptions:
            every kernel EVER VERIFIED NUMERICALLY (chap7 tf32+bf16, sec2_top x3, sec3 x3,
              sec4 x2, 140/03, 154/01-03, both _swz probes -- 13 of 13) has A=(M K), B=(N K);
            every violator (12 files) is COMPILE-ONLY or a never-executed probe.
        Nothing remains that implicates %wgmma-make-desc's no-swizzle LBO=128B/SBO=256B branch.

        THE ONE TRUE CLAIM IN THE ORIGINAL ENTRY SURVIVES, and is now the follow-up: the
        scatter path has still never been executed against a host reference.  Its coverage is
        140/00-wgmma-forms, which is compile-only.  Fixing the two probes' operand shapes and
        running them is a ~2-minute metal check next time a pod is up.  Until then the path is
        UNCOVERED, which is a test gap, not a defect.

[x] 053 FIXED — wgmma-accumulate-via-tile never validated its operand tile shapes, so a
        transposed B compiled clean and computed garbage.  Endeavour 161, 2026-09-02.
        %check-wgmma-shape validated the (M N K) triple and the element type and stopped; nothing
        downstream looked either, because %wgmma-make-desc's LBO/SBO constants are HARDCODED and
        the tile extents reached neither the descriptor nor the instruction.
        THE RULE, from CUTLASS and not from inference: A is (M K), B is (N K), both K-major
        (smem_desc<GMMA::Major::K>, ABLayout<64,8>; the tf32 SS atoms exist only in the _TN form).
        NOTE THE TWO via-tile FORMS GENUINELY DISAGREE, which is why all twelve violators erred
        the same way -- mma-accumulate-via-tile takes B as (Kt Nt).  The errors say so.
        B gets TWO messages: at tf32 (K N) is not a layout the instruction can read at all; at
        16 bits it IS legal hardware via transB=1, and Crisp merely pins transA/transB to (0 0),
        so the refusal there is a fact about this compiler and says so.
        ALSO in 161: %check-wgmma-shape became profile-driven, matching %check-mma-shape's
        two-branch structure -- a new optional :wgmma-shapes profile key (WARPGROUP granularity;
        :mma-shapes is FRAGMENT granularity and is read as such in ~18 places), else the sm_90a
        constraints as a documented fallback.  See tests/spec/161-wgmma-shape-validation/.
        1057/1057 E2E + 232/232 negative + 291/291 unit.  Twelve kernels corrected, none of them
        ever numerically verified, so no measured result moved.
        OPEN FOLLOW-UPS: infer transB from tile orientation at 16 bits; enumerate sm_90a's legal
        wgmma shapes into the builtin h100 profile (deliberately not done -- an incomplete list
        would refuse working benchmark kernels).

[x] 054 AD MINTS TF32 FRAGMENTS FOR 16-BIT OPERANDS — silent WRONG GRADIENT on the NVIDIA
        sync-MMA path.  Found 2026-09-02 running `--filter=159 --differentiate`.
        FIXED 2026-09-03 (endeavour 163 defect C) — see the FIXED block at the end.
        The forward is correct: the module carries exactly one
        mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32 (or .bf16.bf16).  The AD-generated
        *_grad kernel beside it carries THREE mma.sync.aligned.m16n8k8.row.col.f32.tf32.tf32.f32.
        NOT A PRECISION ISSUE, and the emitted PTX settles it: there is NOT ONE fp16->f32
        conversion anywhere in the grad kernel -- its only cvt instructions are integer index
        arithmetic -- and each tf32 mma is fed directly by `ld.shared.b32` from shared memory
        holding PACKED 16-BIT data.  A tf32 m16n8k8 fragment expects 32-bit elements, so the
        backward READS THE WRONG BYTES.  The gradient is garbage, not coarse.
        SCOPE: the sync-MMA VJP only.  The wgmma path got element-type dispatch in endeavour 160
        (%wgmma-k-per-slice / %nvvm-frag-format); the sync VJP still defaults to tf32 fragments
        regardless of operand width, which is the same omission 160 fixed one altitude up.
        Nothing on-metal has ever exercised it: 159's rungs are PTX-validator specs, and no
        VERIFY-AUTODIFF covers a 16-bit sync MMA.
        LIKELY FIX: thread the operand element type into the MMA VJP's fragment minting, the
        sync-path analogue of 160's wgmma work.  Needs an on-metal numeric gradient check to
        confirm, so it is its own piece of work rather than a patch.
        SPECS: tests/spec/159-nvidia-16bit/0{1,2}-sync-mma-{fp16,bf16}-ptx.crisp now carry
        SKIP-WITH[--differentiate] naming this bug.

        FIXED 2026-09-03, endeavour 163 defect C.  The LIKELY FIX line above was right --
        "thread the operand element type into the MMA VJP's fragment minting" is exactly it.
        %mma-via-tile-backward built every backward temporary with a hardcoded FLOAT:

            (float-s (intern "FLOAT" cl-pkg))
            ((dc-slm (make-scratch-matrix FLOAT (mt nt)))     ; an MMA OPERAND
             (at-slm (make-scratch-matrix FLOAT (kt mt)))     ; an MMA OPERAND
             (bt-slm (make-scratch-matrix FLOAT (nt kt)))     ; an MMA OPERAND
             (da-reg (make-register-tile  FLOAT (mt kt) 0.0)) ; accumulator -- correct
             (db-reg (make-register-tile  FLOAT (kt nt) 0.0)))

        The first three are the OPERANDS of the two backward GEMMs and must carry the forward's
        element type.  The accumulators were already right: XMX and the tensor cores take 16-bit
        operands and accumulate in fp32.  %mma-ad-tile-dims-map now records each tile's element
        type as a fourth entry element -- every consumer read only SECOND and THIRD, so the
        extension is backward compatible -- and the VJP stages its operands in it.

        THE SCOPE LINE ABOVE WAS WRONG, and this is the part worth remembering.  It said "the
        sync-MMA VJP only".  The SAME hardcoded FLOAT also broke Intel/SPV, where it presents
        completely differently: %coop-call caches the coop-matrix declaration by NAME alone, so
        a module holding a half FORWARD and a float BACKWARD calls one symbol at two signatures,
        LLVM bitcasts the callee, and llvm-spirv refuses with "FunctionPointers: Can't translate
        function pointer".  ONE cause, two faces -- PTX reads the wrong bytes silently, SPV fails
        to compile.  It had been filed as two unrelated problems (this bug, and a supposed missing
        SPV_KHR_bfloat16 on 155/01,02,04); adding the extension changes nothing.

        VERIFIED BY READING THE EMITTED CODE, not by exit codes:
          - SPV backward: all coop-matrix calls now (half 8x16) A / (half 16x16) B /
            (float 8x16) accumulator, matching the single declare.  No float 8x8 remains.
          - PTX backward: _grad.ptx carries ONLY m16n8k16.row.col.f32.f16.f16.f32
            (and .bf16.bf16 for the bf16 rung).  No tf32 variant survives.

        SAFETY PROPERTY: when the operand element IS float the emission is byte-for-byte what it
        was, so every tf32 kernel is untouched.

        FIVE SPECS UN-SKIPPED: 155/01, 155/02, 155/04, 159/01, 159/02.
        Suite after: 1060/1060 (plain, --debug, --differentiate, and in-process both ways),
        232/232 negative, 291/291 unit.  --single-pass is 1059/1060 on the PRE-EXISTING BUG 043,
        verified by stashing this fix, rebuilding at HEAD and reproducing it there.

        STILL OPEN, uncovered by this work and NOT fixed here:
          - %coop-call's name-only declaration cache (src/codegen.lisp) is a latent hazard for
            any module that legitimately mixes coop-matrix element types.  Making the operands
            homogeneous removes today's collision but not the trap.
          - --debug --differentiate on a 16-bit kernel dies in llvm-as with "Metadata id is
            already used" (!101 emitted twice).  Newly REACHABLE rather than newly broken -- the
            16-bit backward never compiled before -- and no CI pass combines those two flags.

[ ] 055 %coop-call CACHES THE COOP-MATRIX DECLARATION BY NAME ALONE, so two different element
        types in one module silently collide.  Found 2026-09-03 while fixing BUG 054
        (endeavour 163 defect C); NOT fixed there, because making the operands homogeneous
        removes today's collision but leaves the trap.

        src/codegen.lisp, %coop-call:

            (existing (llvm-get-named-function module name))
            (fn (if (null-pointer-p existing)
                    (llvm-add-function module name fnty)   ; FIRST caller wins the signature
                    existing))                             ; later callers REUSE it
            (llvm-build-call2 builder fnty fn args na "")  ; ...but call with THEIR OWN fnty

        __spirv_CooperativeMatrixMulAddKHR is NOT type-mangled: the same name serves every
        element type and shape.  So the first emission fixes the declaration, and any later
        emission at a different signature produces a call whose callee type disagrees with the
        function's.  LLVM represents that as a bitcast function pointer and llvm-spirv refuses:

            FunctionPointers: Can't translate function pointer:
              declare ... @__spirv_CooperativeMatrixMulAddKHR(half 8x16, half 16x16, float 8x16)

        HOW IT WAS SEEN: with BUG 054 present, a half FORWARD and a (wrongly) float BACKWARD
        landed in one module -- 1 matching call and 3 mismatched.  Fixing 054 made the module
        homogeneous and the error went away, which is why this is filed rather than fixed.

        WHY IT STILL MATTERS: any kernel that legitimately mixes coop-matrix element types in
        one module hits it -- e.g. an fp16 and a bf16 MMA in the same file, or a mixed-precision
        epilogue.  The failure mode is an llvm-spirv message that names LLVM internals and gives
        the user nothing to act on.  Worse, it is only loud because llvm-spirv happens to check;
        there is no guarantee a differently-shaped collision is caught at all.

        LIKELY FIX (unverified, and the choice is a real one):
          (a) cheap and safe -- when an existing declaration's type differs from the requested
              fnty, raise a Crisp compiler error naming the two signatures.  Turns an obscure
              backend message into a diagnostic.  Does not enable mixed modules.
          (b) proper -- mangle the emitted name per signature (element type + shape + use), so
              distinct coop-matrix operations get distinct declarations and mixed modules work.
              Needs a check that llvm-spirv still recognises the mangled names as the builtin;
              it may well not, in which case (a) is the honest answer and mixed-type modules are
              a documented limitation rather than a bug.
        Do (a) first regardless: it is correct under either outcome.

[x] 056 --debug --differentiate ON A 16-BIT KERNEL DIES IN llvm-as: "Metadata id is already
        CLOSED 2026-10-13 (housekeeping review): the repro below now compiles (rc=0) and writes the _grad.spv -- most likely cured by the BUG 107 metadata-id fix (endeavour 180).
        used".  Found 2026-09-03 (endeavour 163 defect C).  NEWLY REACHABLE, NOT NEWLY BROKEN --
        before 054 was fixed the 16-bit backward never compiled far enough to reach llvm-as.

        REPRO:
            ./bin/crisp-compile.exe --ir-target=spv --hardware-profile=bmg --debug --differentiate \
              tests/spec/155-typed-mma-shapes/02-fp16-register-tile-spv.crisp

            llvm-as: ..._grad.temp.ll:3815:1: error: Metadata id is already used
            !101 = !{!"none", !"none", ... }        ; ~99 entries

        So the emitted .ll defines !101 twice.  The duplicate is a kernel-argument metadata node
        (the all-"none" list), which points at the SPIR-V kernel metadata injection rather than
        at DIBuilder: the debug metadata and the injected kernel metadata are numbering into the
        same id space and overlap.  Endeavour 156 Phase 0 already touched this area, fixing
        inject-spir-kernel-metadata DISCARDING #0/!dbg on kernels.

        ISOLATION, measured rather than assumed:
            155/02 forward + --debug                      -> exit 0
            tf32 kernel + --debug --differentiate          -> exit 0
            155/02 + --debug --differentiate               -> FAILS
        So it needs a backward kernel AND the wide argument list that the 16-bit backward
        produces.  Not a 16-bit defect as such -- most likely any backward with enough params.

        NOT ON A CI PATH: ci.yml runs --debug and --differentiate as SEPARATE passes and never
        combines them, so this does not turn CI red.  That is also why it went unnoticed.

        LIKELY FIX (unverified): make the kernel-metadata injection allocate ids above the
        highest id already present in the module instead of from a fixed base.  Confirm by
        checking whether the two !101 definitions come from different emitters before changing
        the numbering.

[x] 057 load-tile-at FROM A float GLOBAL INTO A half SCRATCH TILE WRITES 4-BYTE FLOATS INTO A
        2-BYTE-ELEMENT BUFFER.  Silent: it compiles clean, runs, and produces garbage.
        Found 2026-09-04 (endeavour 163) while trying to shortcut a 16-bit gradient check.
        FIXED 2026-09-04 as a compile-time REFUSAL — see the FIXED block at the end.

        REPRO — a kernel with float globals and half tiles:

            (def-type a-mat (matrix float :address-space :global ...))
            (let ((A-tile (make-scratch-matrix half (8 16))) ...)
              (load-tile-at A A-tile (0 0))
              (mma-accumulate-via-tile (8 16 16) C-tile A-tile B-tile) ...)

            ./bin/crisp-compile.exe --hardware-profile=bmg --ir-target=spv <file>   -> exit 0

        THE EMITTED FORWARD SETTLES IT.  Grepping the .opt.ll:
            fptrunc  ...................  ZERO occurrences
            store half ................  ZERO occurrences
            store float ... ptr addrspace(3) ... TWO occurrences
        So the staging loop writes 32-bit floats into SLM that the type system believes holds
        16-bit elements.  Every element after the first is at the wrong offset, and the tile
        overruns its allocation by 2x.  The coop-matrix types in the same module ARE half (23
        mentions), so the MMA then reads packed-half lanes out of float bit patterns.

        OBSERVED EFFECT (via VERIFY-AUTODIFF, which is how it surfaced): analytical=30.87 and
        numerical=0.0 against an expected 1.2 -- the FD is exactly zero because the perturbation
        lands in bytes the kernel never reads as a value.

        NOT the same bug as 054.  054 was the AD path minting tf32 fragments for 16-bit operands
        and is fixed; this is the FORWARD staging path ignoring an element-width mismatch between
        a global and a scratch tile.  A forward-only kernel of this shape is equally wrong.

        LIKELY FIX (unverified): either emit the fptrunc/fpext in the load-tile-at staging loop
        when the source and destination element widths differ, or REFUSE the mismatch at compile
        time with a diagnostic.  Refusing is the safer first move and is probably the right
        long-term answer for a widening/narrowing that the user did not ask for -- a tile whose
        element type differs from its source is far more often a mistake than an intent.  If
        conversion IS wanted it should be spelled in the kernel.

        Note the same question applies to store-tile in the other direction; not tested.

        057 FIXED — 2026-09-04, endeavour 163.  REFUSED AT COMPILE TIME, not converted.

        %tlc-check-elem-match runs from analyze-load-tile-at-expression, which gates EVERY
        lowering (sync staging, cp.async, NVIDIA TMA, SPV async), so one check covers them all:

            load-tile-at: element type mismatch — source A holds FLOAT but tile A-TILE holds
            HALF.  A tile stage is a COPY, not a conversion: it would write FLOAT-sized values
            into a HALF-sized buffer.  Give the tile the source's element type, or stage the
            conversion explicitly (workgroup-stride + a cast) so its cost is visible.

        WHY REFUSE RATHER THAN EMIT AN fptrunc.  An implicit conversion would bury per-element
        casts inside a bulk staging loop whose whole purpose is speed -- the last place in a GPU
        kernel where hidden work is acceptable -- and would silently change the numerics of a
        load the user reads as a copy.  Crisp already prefers a compile-time refusal to a
        helpful guess (BUG 035; 161's wgmma operand-shape refusal).

        IMPLEMENTATION NOTES worth keeping:
          - Types come from a PURE env lookup (find-variable-in-env + parameter-def-type), NOT
            from re-analysing the operands.  Re-analysis would duplicate any side effect the
            real lowering performs on the same sub-expression.
          - The first cut used a hand-rolled canonicalize + (tensor ELEM ...) match and NEVER
            FIRED: a kernel PARAM's type is not a list, it is the generated record name
            TENSOR_FLOAT_2_GLOBAL_COMPACT_LAST, while the let-bound tile's type IS a list.
            get-array-element-type already handles both (it unmangles the template-struct name),
            so it replaced the bespoke extractor.  Any future check over a param type needs the
            same care.
          - Scoped narrow: skipped unless BOTH sides yield an element type.  A register tile or
            a view form is left alone.  This was a refusal added to a green 1061-spec suite, and
            a false refusal is worse than a missed one — THE REGISTER-TILE PATH IS THEREFORE
            STILL UNGUARDED and could carry the same bug.

        NEGATIVE SPEC: tests/spec/163-autodiff-revisit/errors/01-load-tile-elem-mismatch.crisp.
        It is deliberately MMA-FREE: the first draft staged into an MMA, and since the negative
        runner compiles for the GENERIC target with no hardware profile,
        "mma-accumulate-via-tile: only tf32 (16 8 8) is supported without a hardware profile"
        fired first and the rung passed for the wrong reason.

        Suite after: 1062/1062 plain, 1062/1062 --differentiate, 1062/1062 --use-binary --debug,
        233/233 negative, 291/291 unit.  Nothing in the suite relied on a mismatch.

        NOT TESTED, and the obvious next question: store-tile in the other direction.

        044 FIXED — 2026-09-06, endeavour 163.  analytical=84.32 -> analytical=1.2.

            PASS [l0] (A: analytical=1.2 numerical=1.1992188 diff=7.812977e-4)

        THE NUMBER WAS NEVER A SCALE FACTOR.  The ledger's own guess above — "about 70x, close to
        but not exactly 64 or 128" — sent this in the wrong direction for three weeks.  84.32
        decomposes exactly as stage 0 (1.20) + stage 2 (83.12), the two stages that SHARE ring
        slot 0, with stage 1 (42.16, the only stage on slot 1) absent.  The recorded
        `diff=83.12078` is precisely stage 2's contribution.  Three numbers, all accounted for.

        ROOT CAUSE, and it is a general rule: %mma-vjp-scalar-lowering accumulated `+=` into the
        OPERAND ADJOINT, which is a property of the BUFFER.  A reused buffer is the wrong home for
        a per-stage quantity.  Slot 0 therefore held stages 0 and 2 together, and BOTH of its load
        sites scattered that total at their own origin.

        TWO PLAUSIBLE FIXES MEASURED AND REJECTED, recorded so they are not retried:
          - Route rings to the MMA path, which OVERWRITES the operand adjoint instead of
            accumulating.  Does not reach this kernel: Mt=8 Nt=16 Kt=8 and
            %mma-vjp-mma-admissible-p requires `kt mod lcm(sm sn) = 0` — on BMG, 8 mod 16.  145/19
            takes the scalar lowering for a SHAPE reason and would with no ring in the kernel.
            (The ring gate was removed anyway; it was wrong on its own terms and helps 154/03.)
          - Consume-and-reset at the load site.  The backward reverses each loop BODY but iterates
            the loop FORWARD, and this kernel's refill is LAST in the body, so the scatter at
            iteration k would have to emit stage k+2's gradient — two stages before it exists.

        THE FIX.  For a `:ring` operand the scalar lowering accumulates the stage's contribution in
        a LOCAL and scatters it with atomic-add! straight into the GLOBAL gradient at the
        CONSUMING stage's origin — which %ad-reconcile-ring-origin already resolves to the
        consuming loop variable rather than the prefetching one.  The slot adjoint is never
        written, the load-site scatter contributes zero, and iteration order stops mattering.

        NO REVERSE-RING LOGIC.  Nothing inverts a ring, mirrors a prologue or models double
        buffering.  Both new arguments default to NIL and NIL reproduces the previous emission
        byte-for-byte, so every non-ring use is unchanged.

        VERIFIED: 1062/1062 plain and --differentiate, 233/233 negative, 291/291 unit, and all
        25 on-metal gradient checks in the suite still pass — including the tf32 twin
        (1.1994476), the multi-workgroup case (4.9577) and the fp16 rung (1.2000704).  That
        matters because this is a SHARED path: those checks are the safety net for changing it.

        SKIP-WITH[--differentiate] removed from tests/spec/145-mma-autodiff/19-ring-pipelined-vjp-bmg.crisp.

        LATENT AND STILL OPEN: the same `+=`-without-reset remains for a NON-ring buffer reused
        across stages on the scalar path.  No spec covers that today; the ring merely made it
        visible by aliasing two stages onto one slot.  Worth a rung of its own.

[x] 058 FIXED — A REGISTER TILE TOO SMALL TO HOLD ONE FRAGMENT COMPILES TO AN EMPTY KERNEL.
        A register tile is sized (floor M 16) x (floor N 8) fragments, so ANY tile with M < 16
        or N < 8 yields ZERO fragments.  There is then nothing to fill, nothing to store and
        nothing to multiply, the kernel legitimately optimises down to `ret;`, and the compiler
        reports SUCCESS with exit code 0.

        REPRODUCED on the dev box with a plain fp32 kernel -- no fp64, no MMA:
            (let ((C-tile (make-register-tile float (8 8) 2.5)))
              (store-tile C-tile C (0 0)))
        emitted `.visible .entry ... { ret; }`.  The 16x8 control emitted a 49-line body with 4
        st.global.  A double 8x8 tile behaved identically to the float one, which is how we know
        the defect is about the tile SHAPE and not the element type.

        THE GUARD ALREADY EXISTED AND WAS BYPASSED.  %ensure-register-tile-type (src/mma.lisp:1001)
        errors with exactly "dims must be multiples of the 16x8 accumulator fragment".  It never
        fired, because that function is only reached by a make-register-tile NOT bound in a let --
        as the comment at src/mma.lisp:1103 says, a let binding is EXPLODED and
        %explode-register-tiles handles it.  The explode path never re-checked.  So the check was
        live only for the one form nobody writes, and dead for the form every kernel writes.

        FIX: one shared predicate, %register-tile-dims-must-divide, called from BOTH paths so they
        cannot drift apart again.  Hooked into %register-tile-fit-check rather than into
        %explode-register-tiles, because the fit-check is already invoked exactly once per
        register-tile binding on that path and already receives (m n location) -- a small append
        instead of transcribing a 124-line function, which is its own class of risk.  A tile that
        overflows the register budget and a tile that holds nothing are now refused by the same
        function.

        SCOPED TO THE NVIDIA PATH.  On PTX %frag-mn-for-operand returns a hardcoded 16x8 for every
        operand and element type, so the geometry is unambiguous.  On SPIR-V it is derived
        per-element from %spv-mma-shape, and the fit-check receives neither the element type nor
        the operand role -- defaulting to :acc would false-refuse a legitimate A or B tile and
        break shipped Intel kernels.  SPIR-V can reach the same zero-fragment state with a
        mismatched shape; closing it there needs the elem threaded through and is left as its own
        step rather than smuggled in behind a wrong default.  STILL OPEN for SPIR-V.

        FOUND BY endeavour 165 (64-bit MMA).  fp64's only tensor-core shape is m8n8k4, whose
        accumulator is 8x8 -- under the hardcoded fragment in BOTH dimensions -- so every fp64 MMA
        kernel would have compiled clean and done nothing.  The defect itself is older and has
        nothing to do with fp64.

        SPECS: tests/spec/165-64-bit-mma/errors/01-tile-too-few-rows.crisp (short in M, written in
        FLOAT so the type-independence stays on the record) and errors/02-tile-too-few-cols.crisp
        (narrow in N -- the fragment is 16x8, not square, so a check guarding one dimension would
        look correct against half the cases).

[x] 059 set! OF A float VALUE INTO A half / bfloat16 TENSOR ELEMENT STORES A 4-BYTE FLOAT INTO A
        CLOSED 2026-10-18 (endeavour 186, tests/spec/186-contest-fixes/).  Both defects below were real
        and WIDER than the 16-bit types: a set! into ANY storage element (vector / matrix / tensor / cell)
        was never type-checked, and codegen stored the value at its own width.  Probed before the fix:
        double into float wrote 8 bytes, float into double 4, int<->float swapped bit patterns.
          * %check-element-store-type (src/analysis/structs.lisp) now refuses a mismatched element store
            with the rule a plain variable's set! already had -- "convert it explicitly, e.g. (to-half x)"
            (errors/01-03).  Single-value context ((floor x) stores its int); brands compare by base.
          * to-half / as-half / to-bfloat16 / as-bfloat16 were always registered but never exported, so a
            kernel's (to-half x) was a different symbol.  Exported + imported (src/package.lisp).
          * (to bfloat16 x) on SPIR-V emitted `fptrunc float to i16` (bf16 is carried as i16 there): now
            the round-to-nearest-even bit encoding, NaN -> 0x7FC0 (build-cast-if-needed, codegen.lisp).
          * On metal (BMG): 01/02 store exactly the RNE bits, ties-to-even included.
        FALLOUT, all fixed: load-tile-at's default :identity 0 was an INT stored into every tile slot (a
        4-byte store into 2-byte half slots) -- now converted to the tile's element type
        (%element-of-cast).  11 specs stored an int literal into long/ulong elements, a float into a
        long/double cell, or ulong into long; their sources now say 7l / 8ul / (to-double ..).  Two AD
        specs exposed a real backward-pass bug, filed as BUG 126.
        NOT DONE: benchmarks/matmul/common/fill.crisp still uses the fill_u16 workaround below.
        RE-VERIFIED 2026-10-13 (housekeeping review): still SILENT -- (set! (~ B i) 1.5) into a (vector half ...) emits `store float 1.5, ..., align 4`.
        2-BYTE ELEMENT.  Silent: no compile error, no warning, and the kernel runs and writes garbage.
        Found 2026-09-13 while writing benchmarks/matmul/common/fill.crisp (the device-side operand
        fill for the L0 benchmark fixture).  Same class as BUG 057, on a different path: 057 was
        load-tile-at into a half TILE; this is a plain set! into a half/bfloat16 TENSOR element.

        REPRO (put_temp_files_here/fill/fill_try.crisp at the time):

            (def-type fill-bf16 (matrix bfloat16 :address-space :global :align :compact
                                 :contiguous-term :row-major))
            (def-kernel fill_bf16 (&out X ncols modulus)
              (declare #'(&out fill-bf16 ulong ulong => nil)
                       (global-size :derive-from X :strategy :one-thread-per)
                       (local-size :set-to (16 16)))
              (let ((row (to-ulong (get-global-id 0)))
                    (col (to-ulong (get-global-id 1))))
                (set! (~ X row col) (to-float (rem (+ (* row ncols) col) modulus)))))

            ./bin/crisp-compile.exe --ir-target=spv --math-precision=fast --denormal-handling=ftz <file>
                -> exit 0, no diagnostic.   The identical kernel over `half` behaves the same.

        OBSERVED (these are measurements):
          * On metal (BMG, 2026-09-13): the benchmark fixture's verifier reported max_abs_err 339-344
            for bf16 and f16 operands filled this way; the f32 kernel of the same shape verified with
            error 0.  Filling the same buffers with raw uint16 bit patterns (fill_u16) verified exactly,
            so the multiply and the verifier are not at fault.
          * The optimized IR (`--debug`, fill_try.opt.ll), for fill_f16 AND fill_bf16:
                %ui2fp_cast = uitofp i64 %11 to float
                %t_byte_off = shl i64 %iop_tmp30, 1          <- element stride 2 bytes: correct
                %t_ptr_i8   = getelementptr inbounds i8, ptr addrspace(1) %0, i64 %t_byte_off
                store float %ui2fp_cast, ptr addrspace(1) %t_ptr_i8, align 4   <- 4-byte write
            fptrunc to half: ZERO occurrences.  No bf16 encoding (bitcast / lshr 16 / trunc) either.
            fill_f32 is identical except `shl 2`, which is why only the 16-bit kernels are wrong.
          * So each store overwrites the NEXT element's two bytes, and the last element of the buffer
            writes 2 bytes past its end.
          * `(to-half x)` in the kernel body is refused: "Unsupported form 'TO-HALF' found in function
            body."  So there is no spelled-out way to request the narrowing either.
          * Incidental, may be harmless: `rem` over ulong operands emitted `srem`, a SIGNED remainder.
            Correct for values below 2^63; worth a look alongside this.

        EXPECTATION (Chris, 2026-09-13): Crisp requires an explicit `as`/`to` where data can be lost,
        and float -> half / bfloat16 is a narrowing that can lose data.  So an implicit store like this
        should be a COMPILE ERROR, not a silent 4-byte write.  Two defects, then:
          1. the narrowing rule is not enforced on a set! into a tensor element (compiles silently);
          2. codegen stores the value at its SOURCE width instead of the element's width.

        HYPOTHESIS (not verified -- see "bug reports' causes are hypotheses"): the tensor-element set!
        path stores the RHS LLVM value as-is and only uses the element type to scale the byte offset,
        with no coercion step (compare %coop-coerce-scalar, which does fptrunc for half and the
        bitcast/lshr/trunc encoding for bf16 on the coop-matrix path).  If so, every narrowing store
        into a tensor element is affected -- double->float included -- not only the 16-bit types.
        The double->float case has NOT been checked.

        WORKAROUND IN USE: benchmarks/matmul/common/fill.crisp fills 16-bit operands with fill_u16,
        a (matrix ushort ...) kernel writing host-encoded bit patterns, so no float is ever stored into
        a 16-bit element.  Remove it once this is fixed, and use the fixed path as the regression check.

        LIKELY SPEC HOMES: a negative spec refusing the implicit narrowing store (tests/spec/.../errors),
        plus a positive spec that the explicit form stores a correct half / bf16 value on metal.

[x] 060 ARITHMETIC ON FLOATING-POINT HARDWARE VECTORS (float4 etc.) EMITS INTEGER INSTRUCTIONS.
        CLOSED 2026-10-13 (housekeeping review): the fix below (%arith-category) is folded into src/codegen.lisp; 170/05 and 170/08 run in the E2E suite.
        `(* a b)` on float4 emits `mul <4 x float>`, `(+ ...)` emits `add <4 x float>`: invalid IR.
        crisp-compile --ir-target=llvmir exits 0 anyway; --ir-target=spv fails.  Found 2026-09-14
        writing endeavour 170 (op-fma on float4).  OLD: the dispatch dates to 2025-12-19; the only
        device-vector arithmetic spec (054-device-vectors/11-arithmetic) uses ushort2, so integer
        vectors have been fine and float vectors were never exercised.

        REPRO (put_temp_files_here/170-probe/05-fma-float4.crisp at the time):

            (def-type in-c  (cell float4 :address-space :global))
            (def-type out-c (cell float4 :address-space :global))
            (def-kernel k (a b c &out res)
              (declare #'(in-c in-c in-c &out out-c))
              (set! (~ res) (+ (* (~ a) (~ b)) (~ c))))

        OBSERVED (fresh build, 2026-09-14):
          * --ir-target=llvmir -> exit 0.  The kernel body contains
                %iop_tmp   = mul <4 x float> %val, %val32
                %iop_tmp40 = add <4 x float> %iop_tmp, %val39
          * bin/llvm-as.exe on that .ll: "error: invalid operand type for instruction" at the mul.
          * --ir-target=spv -> exit 1.
          * The same kernel over half cells emits correct `fmul half` / `fadd half`.

        HYPOTHESIS (not verified): def-binary-op-codegen (src/codegen.lisp ~1528) picks the float
        instruction only when (crisp-type-category result-type) is :float; a float4 presumably carries a
        vector category, so it falls to the int instruction.  If so, sub and div are affected too
        (div would emit sdiv), and any other dispatch keyed on :float the same way (unary ops,
        comparisons, casts) is worth checking.  Also worth asking why the invalid module was not caught
        by a verifier before writing the .ll.

        LIKELY SPEC HOMES: float2/float4 add/sub/mul/div in 054-device-vectors, checked by hand for
        fadd/fsub/fmul/fdiv.  Endeavour 170 specs 05 (fma-float4) and 08 (saturate-float4) depend on it.

        060 FIXED -- 2026-09-14, endeavour 170 (in overlays/crisp-compiler-overlay.lisp, pending fold
        into src/codegen.lisp).  HYPOTHESIS CONFIRMED: src/types/registry.lisp registers each device
        vector with :category :device-vector and IGNORES the element category it is handed (`_cat`).
        RED showed all four ops (add/sub/mul/sdiv) wrong on float4, double2 AND half3.
        FIX: %arith-category returns the ELEMENT category for a device vector (element found by
        stripping the lane count from the type name); def-binary-op-codegen dispatches on it, and its
        four expansions are re-run.  Non-float types take the integer instruction exactly as before.
        VERIFIED BY HAND: fmul/fadd/fsub/fdiv on <4 x float>, <2 x double>, <3 x half>; llvm-as accepts
        the module; `fast` flags stamp the vector ops under fast precision; a float4 cell kernel now
        compiles to SPV (FMul/FAdd) and PTX.  Suites: unit 341/341, negative 235/235, E2E 1074/1079
        (the 5 failures are the unimplemented endeavour 170 op-fma specs).
        SPEC: tests/spec/054-device-vectors/29-float-vec-arithmetic.crisp.
        FOLLOW-UP (not verified): integer division always emits sdiv, even for unsigned types; see 059's
        `srem` note.  A candidate bug; not yet filed.

[ ] 061 AUTODIFF OF DEVICE-VECTOR (float4 etc.) VALUES FAILS: THE ADJOINT IS MINTED AS A SCALAR float.
        Found 2026-09-15 in endeavour 170 (spec 05-fma-float4 under --differentiate).  Pre-existing and
        independent of the new ops.

        REPRO (put_temp_files_here/170-probe/05-fma-float4.crisp at the time; no endeavour-170 op in it):

            (def-type in-c  (cell float4 :address-space :global))
            (def-type out-c (cell float4 :address-space :global))
            (def-kernel k (a b c &out res)
              (declare #'(in-c in-c in-c &out out-c))
              (set! (~ res) (+ (* (~ a) (~ b)) (~ c))))

            ./bin/crisp-compile.exe --ir-target=llvmir --differentiate <file>
                -> exit 1: "Type mismatch for operator '+'. Cannot operate on FLOAT and FLOAT4."

        OBSERVED: the same message for (op-fma a b c) on float4.  The scalar-float and half->float widened
        kernels differentiate correctly (170/01-04; the half adjoints are promoted to float).
        HYPOTHESIS (not verified): the adjoint initializer picks the promoted SCALAR adjoint type from the
        element category and never builds the vector type, so `(+ x_adj term)` mixes float and float4.
        (Vector-typed adjoints are also why BUG 060 hid: no differentiable spec exercised float vectors;
        the 054 specs are forward-only.)
        SPECS WAITING ON IT: 170/05 (SKIP-WITH[--differentiate] citing this bug).

[x] 062 UNSIGNED INTEGER DIVISION (AND rem) EMITS A SIGNED DIVIDE.  `(/ a b)` on uint emits `sdiv i32`;
        FIXED 2026-10-12 (endeavour 185 P0): semantic-div uses udiv for unsigned; rem / mod expand through /.  Spec 185/06 on the BMG.
        `(rem a b)` on ulong lowers through `sdiv i64`.  Wrong answers for any operand >= 2^(bits-1): e.g.
        (/ 4000000000 2) on uint reads the dividend as -294967296.  Found 2026-09-15 (endeavour 170 night
        run), following the note in 059 (`srem` on ulong) and the 060 follow-up.  NOT FIXED -- it touches
        shared scalar arithmetic and needs its own suite run.

        REPRO (put_temp_files_here/170-probe/udiv.crisp):
            (def-function udiv (a b) (declare #'(uint uint => uint)) (/ a b))
            (def-function urem (a b) (declare #'(ulong ulong => ulong)) (rem a b))
            ./bin/crisp-compile.exe --ir-target=llvmir <file>
                ->  %iop_tmp = sdiv i32 %a1, %b2
                    %iop_tmp = sdiv i64 %mod-x2114, %mod-y2125

        CAUSE (read, not a guess): src/codegen.lisp `(def-binary-op-codegen semantic-div llvm-build-sdiv
        llvm-build-fdiv ...)` -- the macro has one integer instruction per op, and the comment above it
        says "Div logic might need special handling for signed/unsigned later".  The rem lowering
        evidently builds on the same division.
        LIKELY FIX: pick llvm-build-udiv when %arith-category (added for 060) is :unsigned-int; check how
        rem/mod are lowered.  LIKELY SPEC HOME: a HOIST-EXPECT on metal with a uint dividend >= 2^31.

[ ] 063 A MULTI-VALUE BINDING FROM ANYTHING BUT A REGISTERED FUNCTION GETS A SILENT ZERO GRADIENT.
        Found 2026-09-15 in endeavour 170.  generate-backward-walk's process-form handles a binding
        (V0 V1 ... EXPR) only when (car EXPR) is in *differentiable-functions*; otherwise the clause's
        `when` returns NIL and NOTHING is emitted -- no error, no warning.

        OBSERVED (verified): (let ((s c (op-sincos-approx (~ x)))) (set! (~ res) (+ s c))) compiled with
        --differentiate: the backward accumulated s_adj and c_adj and never propagated to x_adj, so the
        kernel's x gradient was 0.  Endeavour 170 now splits op-sincos-approx bindings before the walk
        (decision D19), so THAT case is fixed and metal-verified (170/38).
        SCOPE (hypothesis, not checked): any other builtin that produces multiple values in a let (e.g. the
        two-value floor/truncate/round forms, if they flow a float) would hit the same silent zero.
        LIKELY FIX: make the clause's fall-through an error ("no backward rule for multi-value producer X")
        instead of NIL, then give each real producer a rule.  (Note the 038 comment just above it: a void
        statement is shaped exactly like a binding after ANF, so the error must not fire on statements the
        earlier clauses already handle.)

[ ] 064 SCRATCH TILES BOUND IN A NESTED LET ARE NOT DIFFERENTIABLE: THE ADJOINT IS MINTED AS A
        SCALAR float WHERE THE BACKWARD WANTS A TENSOR.

        A `make-scratch-matrix` bound in a let INSIDE `tile-stride` (rather than in the
        kernel's top-level let) fails under `--differentiate`:

            Type mismatch! Expected (TENSOR FLOAT 2 LOCAL COMPACT LAST) but inferred FLOAT.

        or, where the tile is read in an arithmetic position:

            Type mismatch for operator '+'. Cannot operate on
            (TENSOR FLOAT 2 LOCAL COMPACT LAST) and FLOAT.

        REPRO (no macro involved -- plain tile-stride, plain user let):
          put_temp_files_here/167/ad-c.crisp.  Moving the SAME bindings to the enclosing let
          (ad-b.crisp) differentiates fine, so it is the binding POSITION, not the kernel.

        SCOPE.  Narrow.  A REGISTER tile in the same position is fine (167 specs 02/03/11
        differentiate clean), because the register path pre-lowers and explodes before the AD
        walk.  Only scratch is affected.

        LIKELY CAUSE (hypothesis, not verified -- see the standing note that bug CAUSE lines
        here have been wrong before).  There are two mechanisms that pair a `<var>_ADJ` with a
        scratch binding: the `scratch-adj-bindings` collection in `generate-backward-walk`
        (src/autodiff.lisp ~2506) which loops over FLAT-ANF, and `%augment-scratch-adj-bindings`
        (~1177) reached from the LET clause of the backward walk (~2303).  The flat-anf scan
        does not reach a nested body -- the same shape as the endeavour 163 finding -- so the
        nested tile falls through to the generic scalar adjoint (`0.0`).  Worth checking
        whether the backward walk descends into `tile-stride` at all before assuming the LET
        clause is reached.

        FOUND BY.  Endeavour 167.  `:let` on matrix-multiply-tile-stride made this shape
        reachable from the macro, which is how it surfaced -- but it PREDATES 167 and is
        reproducible with no macro at all.  167 specs 01 and 09 carry
        `SKIP-WITH[--differentiate]` naming this bug; remove those skips when it is fixed.

[x] 065 (dotimes (i N 0) ...) NEVER TERMINATED -- AN UNBOUNDED LOOP IN A LANGUAGE THAT FORBIDS THEM.
        The dotimes codegen tested only `i < limit` and stepped `i += stride`, so a stride of 0
        left the loop variable unchanged and the kernel spun until the GPU watchdog killed it.
        A NEGATIVE stride on a signed dotimes did the same thing: i ran away from the limit and
        the test never went false.  Nothing rejected either one: no analyzer check, no codegen
        guard, no spec.

        FOUND BY.  Endeavour 172, while writing the termination gates (decision D3) for the
        dotimes VARIANTS.  The variants had to gate init / stride / factor to keep Crisp's
        no-unbounded-loops promise; plain dotimes turned out to have the same hole all along.

        FIXED.  Endeavour 172, same rule as D3:
          - literal stride < 1  -> compile error ("dotimes: stride must be greater than 0")
          - runtime stride that cannot advance the variable -> the loop runs ZERO iterations
            (an entry guard: `ne stride 0` unsigned, `sgt stride 0` signed).
        The guard folds to `br i1 true` for the constant strides every existing dotimes has,
        so no loop in the suite changed shape.
        Specs: tests/spec/092-dotimes/errors/02-zero-stride.crisp (compile error) and
        tests/spec/092-dotimes/08-runtime-stride-gate.crisp (on metal: stride 0 and stride -1
        both run 0 iterations; a regression HANGS the GPU rather than returning a wrong number).

[x] 066 SPIR-V SUBGROUP-SIZE PINNING NEVER FIRED FOR ANY DIFFERENTIATED KERNEL.
        *kernel-dispatch-declarations* is keyed by kernel name symbol, and the generated
        <NAME>_GRAD kernel is not registered under its own name.  So
        %emit-spirv-subgroup-size-execution-mode (endeavour 156) read a NIL local-size for
        every gradient kernel and declined to pin -- while its forward twin pinned normally.

        WHY IT MATTERS.  On Intel the driver picks the subgroup size (8/16/32) when nothing
        pins it.  A backward pass therefore ran at a width nobody guaranteed, silently, while
        the forward pass ran at the profile width.  MMA gradient kernels are exposed too:
        their warp counts are computed from :simd-width, so the backward opted out of a
        contract the forward keeps.  It degrades into a WRONG ANSWER, not a failure, which is
        why nothing surfaced it for this long.

        FOUND BY.  Endeavour 173.  The new D7 gate (a kernel that shuffles must have a pinned
        subgroup size on SPIR-V) refused a _GRAD kernel that had a perfectly good
        (local-size :set-to 64); the log read
            subgroup pinned for DIFF_SHUFFLE_XOR = T
            subgroup pinned for DIFF_SHUFFLE_XOR_GRAD = NIL

        FIXED.  Endeavour 173, %173-ensure-grad-dispatch-decls in the compiler overlay: a
        _GRAD kernel with no entry of its own inherits the forward kernel's plist (strip the
        trailing _GRAD, find-symbol the base, reuse it).  Deliberately done at the EMIT site
        rather than inside 173's gate, so 156's own pinning starts working rather than only
        this endeavour's check.  If another generated-kernel suffix ever joins _GRAD, this
        needs widening.

[ ] 067 VERIFY-AUTODIFF CANNOT EXPRESS A DOUBLE MATRIX INPUT -- IT READS numerical=0.0.
        tests/verify-autodiff-runner.lisp writes and reads every buffer as a 4-BYTE FLOAT
        ("NIL, the default, means every input is 4-byte float").  Endeavour 163 added a
        2-byte path so half operands could be filled; there is no 8-byte path.
        %vad-elem-bytes-of-type DOES answer 8 for double, so the buffer is SIZED correctly and
        then filled with 4-byte floats: the kernel reads a garbage double, the finite
        difference sees nothing move, and the check fails with numerical=0.0 for a reason that
        has nothing to do with the derivative.

        NOT the same as double AD generally, which works -- 124/05, /06 and /11 differentiate
        doubles happily, because they use double CELLS, a different path from a matrix input.

        FOUND BY.  Endeavour 173 spec 12 (the 64-bit shuffle VJP), which read
        analytical=1.0 numerical=0.0 against an expected 4.0.  That spec now claims only that
        the 64-bit decomposition COMPILES under --differentiate; its numeric check is written
        out in the header and should be restored when the runner grows an 8-byte path.

[ ] 068 (hardware-stride :warp-idx ...) HARDCODES A WARP OF 32 AND IS WRONG ON INTEL.
        RE-VERIFIED 2026-10-13 (housekeeping review): still open -- src/analysis/control.lisp still says "hardcoded to 32".
        src/analysis/control.lisp says so in its own docstring -- the chunk size is "currently
        hardcoded to 32 as a placeholder for (get-warp-size)".  Under a profile with
        :simd-width 16 it strides by 32 over 16-lane warps.

        FOUND BY.  Endeavour 173, while establishing that (warp-size) did not exist.  173 adds
        it as a compile-time constant resolved from the active profile, so the fix is now
        available: substitute (warp-size) for the literal 32 at that site.  Left OPEN because
        it is a behaviour change to an existing construct and wants its own spec.

[x] 069 let* COMPILED FORWARD, DIED UNDER --differentiate, AND BLAMED SET!.
        :crisp-language deliberately does not import let/let* from CL, so let* in Crisp source
        was MINTED as a fresh symbol -- and then aliased onto the LET analyzer by BOTH
        register-control-analyzers and register-mma-analyzers.  Forward compilation produced
        byte-identical SPIR-V to let.  But only the expression analyzer knew: the uniformity
        pre-pass matches the operator name "LET" exactly, and the AD walk runs before semantic
        analysis and knows only let.  So a kernel using let* worked until someone added
        --differentiate, at which point it failed with
            Function SET! is not differentiable.
        naming an operator that differentiates perfectly well.

        THE REAL POINT: let* was never needed.  Crisp's LET is ALREADY SEQUENTIAL (and
        destructures multiple values) -- stated in 167/09 and relied on by 145/14.

        FOUND BY.  Endeavour 173: all four A|D specs failed this way with no shuffle in them.

        FIXED.  Endeavour 173 rejects the :crisp-language spelling with a clear message
        ("Crisp has no LET*. Use LET -- ..."); common-lisp::LET* stays registered since no
        lowering generates a crisp-language LET* form.  Guarded by
        tests/spec/004-let/errors/01-let-star-rejected.crisp.  Five pre-existing specs used
        let* (092/08, 170/26, 170/28, 170/29, 172/08) and were converted to let.

[x] 070 FIXED -- A SYMBOLIC SCRATCH SIZE COMPILED, EMITTED METADATA, AND THEN DIED AT HOIST.
        (make-scratch-vector float :match-workgroup-size) and its siblings were accepted by the
        front end and written verbatim into the metacrisp as :size-expr, but NOTHING ever
        resolved them.  %extract-scratch-size-expr (src/analysis/structs.lisp) takes the size
        argument as (second args) without examining it, the compiler passes it straight through,
        and both hoisters then accepted only an integer or a list of integers:

            Error: Scratch tensor sv_from_wg_warp_scratch_1: :size-expr
                   MATCH-NUM-WARPS-PER-WORKGROUP is neither an integer nor a list of 1 integers.

        So the vocabulary was designed and documented but had no consumer anywhere in the chain.

        WHY IT HID FOR SO LONG.  No spec combined a symbolic size with a hoist run.  074 uses
        :match-workgroup-size in compile-only specs (074/01's own header admits its validator was
        never written), and 075 asserts :match-warp-tile in metadata validators that never resolve
        it either.  Both pass with the feature entirely absent.

        FOUND BY.  Endeavour 175, which needs it: EVERY reduction macro in the design
        (reduce-workgroup, grid-reduce-atomic!, -cas!, -last-man!, -second-stage!) auto-generates
        its scratchpad with :match-num-warps-per-workgroup, so none of them could work.

        FIXED.  Endeavour 175, in the HOISTERS rather than the compiler -- deliberately.  Crisp is
        kernel-only with no runtime: the generated .cpp/.cu is sample host code the user may adapt
        or discard, and the real launch geometry is chosen by whoever enqueues.  (local-size ...)
        is author INTENT for fitting the launcher, not a fact to compile against, so folding the
        size to a literal at compile time would bake in an assumption the host may violate -- a
        kernel handed a 4-element buffer could be launched with 8 warps and corrupt silently.
        Guarded by tests/spec/175-reductions/02-scratch-match-num-warps.crisp, which makes the
        size OBSERVABLE (4 warp leaders stamp their ids, thread 0 sums exactly 4 slots => 6)
        rather than merely declaring a symbolic vector; verified on BMG.
        Scoped to RANK 1: a symbolic size names one length, and the scalar rule makes a SQUARE
        tensor, so rank-3 :match-workgroup-size would mean wg^3 elements of SLM (074/01 and
        074/03 do exactly that and never noticed).  :match-num-workgroups is refused for now --
        under :strategy :strided the group count is computed at RUNTIME from the device, so it
        does not exist at hoist time; it arrives with grid-reduce-last-man!.

[ ] 071 THE TWO HOISTERS RESOLVE SYMBOLIC SCRATCH SIZES DIFFERENTLY.  Not a defect in either
        backend -- a documented asymmetry, recorded so it is not mistaken for one later.

        L0 emits a C++ EXPRESSION over named geometry constants (wg_size, warp_size), so editing
        the generated launcher's geometry re-sizes every dependent scratch buffer.  Each local
        tensor gets its own zeKernelSetArgumentValue(..., bytes, nullptr), so the sizes are
        independent and an expression costs nothing.

        CUDA folds to an INTEGER from the declared geometry.  All workgroup-local scratch shares
        ONE dynamic-shared blob: compute-total-shared-bytes sums it, that number becomes the
        sharedMemBytes launch argument, and each param is handed a running byte offset into it
        (the BUG 046 fix).  An expression-valued total would break this hoist-time decision in
        %emit-launch-base, which chooses whether to request the >48KB opt-in:

            (when (and shared-bytes (> shared-bytes 32768))
              ... cuFuncSetAttribute(..., MAX_DYNAMIC_SHARED_SIZE_BYTES, N))

        That is a decision about a value which, made dynamic, would not exist until launch.

        CONSEQUENCE: retuning a CUDA launcher's block size requires REGENERATING it, because its
        scratch sizes were fixed when it was generated.  The L0 launcher re-sizes itself.
        Closing the gap means expression-valued offsets, an expression-valued blob total, and a
        runtime-conditional attribute call -- reworking the shared-memory path BUG 046 only just
        stabilised.  Deferred on purpose, not overlooked.

        RELATED WART (L0, same endeavour): the workgroup size appears TWICE in the generated L0
        launcher -- as wg_size_x/wg_size_y and again as literals in zeKernelSetGroupSize.  Phrasing
        the call against the constants works but breaks nine STRATEGY-EXPECT directives
        (089-strategy/10,11,12,13,15,16x2,17 and 118-async-misc/10), which pin that call's literal
        text -- that being exactly what 089-strategy exists to check.  Updating them is a
        deliberate change to what the suite pins; until then the emitted comment names the second
        site so the edit is discoverable.

[x] 072 FIXED -- THE 173 WARP BUILTINS WERE MISSING FROM THE AUTODIFF SKIP LIST, so any
        differentiated kernel mentioning (warp-size), (warp-id), (warp-lane) or (warp-count)
        was refused with a message pointing away from the fix:

            Function WARP-SIZE is not differentiable.  Wrap the kernel in 'forward-only'
            if differentiation is not needed...

        The kernel IS differentiable; a warp width has no derivative, exactly as a local id
        has none.  %backward-skip-fn-p-145p1 (src/autodiff.lisp) already lists every sibling --
        GET-LOCAL-ID, GET-LOCAL-LINEAR-SIZE, GET-NUM-GROUPS, SYNC-WORKGROUP and the rest --
        and endeavour 173 added four more of the same kind without adding them here.

        WHY 173 DID NOT NOTICE.  Every 173 spec using these builtins in a differentiated kernel
        carries SKIP-WITH[--differentiate] for an unrelated reason, and the two that do
        differentiate (09, 10) use only shuffle-xor / -up / -down, whose operands are VALUES
        rather than coordinates.  So no kernel had ever put a warp builtin in the path of the
        backward walk.  Same shape as BUG 066: 173's forward work was complete and its AD-side
        registration was not.

        FOUND BY.  Endeavour 175 spec 09, the first differentiated kernel to call (warp-size).
        FIXED.  Endeavour 175: the four names join the gradient-inert prefix list.

[ ] 073 CROSS-THREAD DATAFLOW THROUGH SCRATCH IS INVISIBLE TO THE AUTODIFF WALK, so a
        reduction written by hand differentiates to a SILENTLY WRONG gradient.

        MEASURED, not theorised.  tests/spec/175-reductions/09 runs a workgroup sum where all
        64 threads read the total, so d(sum C)/dA = 64.  On BMG:

            analytical=1.0   numerical=64.00012   diff=63.000122

        The finite difference (ground truth, on hardware) says 64.  The compiler said 1.0 --
        which is precisely the derivative you get if the reduction were the IDENTITY.  The
        backward pass lost the whole reduction.

        CAUSE.  The AD walk models SINGLE-THREAD dataflow.  It reverses one thread's
        instruction stream correctly, but thread j's write to sv[j] being read by thread i is a
        CROSS-THREAD edge, and no per-thread walk can see it.  The fan-in therefore vanishes and
        the chain collapses to v -> v.

        THE GENERAL RULE, worth stating because it is not obvious: communication between
        threads needs a STATED VJP; it cannot be recovered by reversing instructions.
        reduce-warp differentiates correctly ONLY because shuffle-xor carries an explicit VJP
        (173) that models the cross-lane transpose.  Shared memory has no such rule.

        SCOPE IS WIDER THAN reduce-workgroup.  Giving reduce-workgroup a semantic VJP fixes the
        library construct, but a USER who writes their own scratch-based reduction and asks for
        --differentiate still gets a silently wrong answer.  Open question worth deciding: should
        the compiler REFUSE to differentiate a kernel whose backward walk crosses a local-scratch
        write/read pair it cannot transpose, rather than quietly producing a number?  A wrong
        gradient with no failure is the worst outcome available, and it is what ships today.

        FOUND BY.  Endeavour 175, measuring whether reduce-workgroup's AD could be left to the
        ordinary backward walk (it cannot).  Spec 09 pins the ANSWER (64) rather than any
        mechanism, so it stays valid whatever the construct is built from.

[ ] 074 THE VERIFY-AUTODIFF RUNNER IS A THIRD CONSUMER OF :size-expr AND STILL CANNOT RESOLVE A
        SYMBOLIC SCRATCH SIZE.  BUG 070 taught both hoisters to resolve :match-num-warps-per-
        workgroup and friends; tests/verify-autodiff-runner.lisp allocates scratch buffers of its
        own and was missed, so a VERIFY-AUTODIFF spec whose kernel uses a symbolic size dies with

            Runner error: The value :MATCH-NUM-WARPS-PER-WORKGROUP is not of type NUMBER

        That is a RUNNER failure, not a compile or hoist failure, so 070's fix did not cover it
        and its specs did not catch it.  The runner knows the launch geometry it is about to use
        (it sets group size itself), so it can resolve these the same way the L0 hoister does.

        FOUND BY.  Endeavour 175 spec 09, which wants the symbolic form and currently hard-codes
        an explicit 4 with a comment saying why.  Restore the symbolic form when this is fixed.

[x] 075 FIXED -- BUG 066's _GRAD INHERITANCE COPIED THE WHOLE DISPATCH PLIST, so a derivative
        advertised SCHEDULING declarations nobody gave it.

        066 let a _GRAD kernel inherit its forward twin's dispatch declarations so 156's SPIR-V
        subgroup pinning could find a local-size.  It copied the entire plist -- but that plist
        holds more than launch geometry: src/metadata.lisp reads :cluster-size and
        :cluster-size-decl out of it, and :mma-lowering and :effective-cluster-size live there
        too.  So the BACKWARD kernel's metacrisp began carrying a cluster size, which
        152-DSMEM-Cluster/05 exists to forbid:

            the BACKWARD kernel's metacrisp carries :cluster-size.  Scheduling declarations
            must not propagate into a derivative -- cluster-size says where bytes arrive, not
            what is computed.

        FIXED by a WHITELIST: a gradient kernel is LAUNCHED like its forward twin, so it
        inherits :global-size / :local-size / :num-groups, and is not SCHEDULED like it, so
        everything else stays behind.  Deliberately a whitelist rather than a blacklist -- a new
        scheduling key added to the plist later must not start leaking into derivatives because
        nobody remembered to exclude it.

        WHY IT SURVIVED SO LONG.  The check is a --metadata validator on the BACKWARD kernel, so
        it runs only in the --differentiate phase -- which CI runs and local work usually does
        not.  173's overlay carried the same over-broad copy from the start; folding 066 into
        src/ preserved it rather than introducing it.

        FOUND BY.  Endeavour 175, running the full --differentiate phase after touching shared
        autodiff code (the 072 skip list and the reduce-workgroup VJP).  Worth the habit: three
        of this endeavour's findings -- 066, 072 and this -- are all cases where the forward
        work was complete and the AD-side consequence went unrun.

[x] 076 FIXED -- A WARP COLLECTIVE INSIDE ANY SUB-FUNCTION WAS REFUSED ON SPIR-V, even when the calling
        kernel is perfectly pinnable.  173's D7 check is applied at the wrong SCOPE.

            this kernel uses a shuffle, but its SPIR-V subgroup size cannot be pinned...

        %173-subgroup-pinned-p looks up *kernel-dispatch-declarations* under the name of the
        function CURRENTLY BEING GENERATED.  For a helper that is the helper's own name, which
        has no dispatch declarations, so the lookup returns NIL and the calling kernel's
        (local-size :set-to 64) is never consulted.  Subgroup size is a KERNEL execution mode;
        a sub-function does not have one.

        ISOLATED with plain #'+ and no templating -- a four-line helper that calls reduce-warp
        and a one-kernel caller.  Nothing to do with binops or higher-order functions; those
        merely make it unavoidable.

        WHAT IT BLOCKS.  Any library factoring of a warp reduction, and specifically the
        monomorphized-binop pattern Crisp is built for: a def-function taking #'(T T => T) and
        forwarding it to reduce-warp cannot be compiled at all.  Guarded by
        tests/spec/175-reductions/11, which is RED.

        THE FIX IS A SCOPE DECISION, not a one-liner, because D7 guards a real hazard: on Intel
        an unpinned kernel runs at a driver-chosen width and a reduction compiled for another
        width returns a WRONG ANSWER rather than failing.  Three candidates:

          (A) skip D7 for non-entry-point functions.  Helpers compile; but a kernel whose
              shuffle lives ONLY inside a helper then escapes the check entirely -- the exact
              hole D7 exists to close.
          (B) make it a KERNEL property by reachability: mark functions that shuffle during
              analysis (where *call-graph*, src/analysis/core.lisp, is live), then at codegen
              require pinning of any kernel that reaches one.  Correct; the most work.
          (C) module-conservative: if anything in the module shuffles, every kernel must be
              pinnable.  Safe and cheap, but refuses a module that merely happens to contain an
              unrelated unpinnable kernel.

        FOUND BY.  Endeavour 175, writing tests for custom binops at Chris's request.  The
        custom-binop path itself is fine -- spec 10 runs reduce-workgroup with a user-defined
        max on hardware (63 63 63 63).  It is the FORWARDER that cannot compile.

        FIXED.  Endeavour 175 took route (B): D7 is now asked ONCE PER KERNEL over the CALL
        GRAPH -- a kernel that transitively reaches a warp collective must have a pinned
        subgroup size.  %175-reaches-warp-collective-p walks *call-graph* from the kernel
        (cycle-safe) and scans each function's stored body in *fn-normalized-info* for a
        collective operator; both are endeavour 120's tables, used here for the same
        interprocedural purpose.  The check runs in
        %emit-spirv-subgroup-size-execution-mode, which already runs per kernel and already
        computes pinnability, and the per-shuffle check in %shuffle-check-pinned became a no-op.

        STRICTLY MORE COMPLETE than what it replaced, which is the point: the per-shuffle form
        could only see the function it was generating, so once helpers were allowed at all, a
        kernel whose only shuffle lived in a helper would have escaped D7 entirely.  The scan is
        syntactic and over-approximates (a shuffle in a branch that never runs still counts),
        which is the safe direction for a guard whose failure mode is a wrong answer.

        Guarded by tests/spec/175-reductions/11 (now green on hardware: 15 120 2 3, two
        instantiations of one forwarder) and by 173-shuffles/errors/06, which still refuses an
        unpinnable kernel and pins the original "cannot be pinned" wording.

[x] 077 FIXED -- atomic-add! INTO AN &out PARAMETER PRODUCED A ZERO GRADIENT, SILENTLY.  A grid-level
        accumulation compiles under --differentiate and returns analytical=0.0 where the true
        derivative is 1.0.

        MEASURED.  tests/spec/175-reductions/16 is four lines: each of four threads atomically
        adds its own input element into out[0], so out[0] = SUM of A and d(out[0])/dA[2] = 1.0
        exactly -- independent of thread count, warp width, and accumulation ORDER, which matters
        because atomics do not guarantee order.  The harness reports

            FAIL (A: analytical=0.0 expected=1.0 diff=1.0 > atol=0.01)

        Not wrong by a factor: the gradient never flows back to the input at all.

        CAUSE.  The autodiff machinery knows atomic-add! only as a WRITTEN PLACE -- it appears in
        the primal-replay place collector (src/autodiff.lisp, alongside SET! and the other
        atomics) so a replay knows the location was touched.  Nothing propagates a derivative
        through it.  The two other mentions of ATOMIC-ADD! in that file are the MMA VJP EMITTING
        one to accumulate gradients, not differentiating a user's.  It is not on the
        gradient-inert skip list either, which would at least have been a deliberate choice --
        it simply has no backward rule.

        SAME CLASS AS BUG 073, one level up.  073 is cross-THREAD dataflow through shared scratch
        being invisible to a per-thread backward walk; this is cross-WORKGROUP dataflow through a
        global atomic, invisible for the same reason.  The general rule stands: communication
        between threads needs a STATED derivative and cannot be recovered by reversing
        instructions.

        CONSEQUENCE FOR grid-reduce-atomic!.  Its phase 2 is exactly this atomic, so the construct
        cannot be differentiated by COMPOSITION of its parts, which was the plan: reduce-workgroup
        now has a correct VJP (spec 09) and the atomic does not.  It needs a stated VJP of its own,
        the same way reduce-workgroup did.  The rule is simple -- out = SUM over the whole grid of
        x_t, so xbar_t = outbar[0] in every thread, a broadcast of one global cell needing no
        communication at all.

        THE USER-FACING TRAP IS WIDER than the reduction library.  Anyone hand-writing a
        grid-level accumulation with atomic-add! and asking for --differentiate gets zeros with no
        diagnostic.  Worth deciding, with 073, whether the compiler should REFUSE to differentiate
        an atomic write it has no rule for rather than quietly returning nothing.

        FOUND BY.  Endeavour 175, checking grid-reduce-atomic!'s dependencies before implementing
        it.  The construct's forward path is otherwise ready: (grid-level) / (workgroup-level)
        declarations already exist and are enforced by %check-context-declarations, and
        atomic-add! / -min! / -max! are all registered.

        CONFIRMED BY A/B, because the first measurement used a harness path that turned out to be
        unreliable on its own (VERIFY-AUTODIFF with output-vec reports `expected=` rather than
        `numerical=` -- it does not compute a finite difference, so it could not corroborate).
        Re-run with output-mat, which does compute one, and with the rule toggled:

            rule OFF:  analytical=0.0  numerical=1.0      <- the defect
            rule ON :  analytical=1.0  numerical=1.0      <- fixed

        The hardware finite difference is ground truth in both rows, so the bug was real and the
        fix is verified rather than merely plausible.

        FIXED.  Endeavour 175 registers VJPs for the atomics, split by whether the operation is
        LINEAR in its value argument:

          atomic-add!  ->  vbar += adj(place)        linear, coefficient +1
          atomic-sub!  ->  vbar -= adj(place)        linear, coefficient -1
          atomic-inc! / -dec!  ->  :inert            no value argument; the increment is a
                                                     constant, so zero really IS the gradient
          atomic-min! / -max!  ->  REFUSED           the adjoint routes only to the thread that
                                                     supplied the winning value, which needs an
                                                     argmin/argmax the forward pass never records
          atomic-xchg! / -set! / -cas!  ->  REFUSED  two outputs, or a conditional write

        THE RULE WAS ALREADY WRITTEN DOWN, which is what made it cheap: %gfw-process-set! emits
        exactly `(set! v_adj (+ v_adj (~ t_GRAD i)))` for (set! (~ t i) v), and `out[i] = v` and
        `out[i] += v` have the SAME derivative with respect to v.  ONE DIFFERENCE was easy to miss
        by copying: in the SCRATCH branch %gfw-process-set! also ZEROES the destination adjoint,
        because a set! destroys the old value.  An atomic-add! accumulates onto it, so zeroing
        there would drop a real contribution -- it is deliberately absent.

        Guarded by tests/spec/175-reductions/16, which pins the NUMBER (1.0) against a finite
        difference rather than merely compiling.

[ ] 078 VERIFY-AUTODIFF DOES NOT COMPUTE A FINITE DIFFERENCE FOR A VECTOR INPUT (A=[...]), so
        such a spec checks the analytical gradient against the DIRECTIVE's own expectation and
        nothing else.  The report reads `analytical=X expected=Y` where a matrix-input spec reads
        `analytical=X numerical=Y`.

        CORRECTED 2026-09-22.  This entry originally blamed output-vec, which is WRONG: spec 23
        uses `A=4x16 ... output-vec=1` and does get a finite difference.  The axis is the INPUT --
        a matrix input is differenced, a vector input is not.  The original diagnosis came from
        spec 16's first draft, which changed input and output shape together and so could not
        separate them.  Two variables, one experiment.

        That is a weaker test than it looks: the whole value of VERIFY-AUTODIFF is corroborating
        the compiler against an independent measurement on hardware, and with output-vec there is
        no independent measurement -- only the author's arithmetic, which is exactly the thing
        most likely to be wrong in a subtle case.

        FOUND BY.  Endeavour 175 spec 16, first written with output-vec=1 because the design doc
        specifies grid-reduce-atomic!'s return-vec as a length-1 vector.  It reported
        analytical=0.0 with no numerical column; the spec was rewritten to output-mat=4x16, which
        produced the finite difference that made the A/B above conclusive.  Sibling of BUG 074 --
        both are the VERIFY-AUTODIFF runner being narrower than the directive surface suggests.

[ ] 079 A COMPARISON AGAINST (get-local-id 0) IS UNRELIABLE ON SPIR-V -- the branch is never
        taken, and whether it misbehaves depends on what ELSE in the kernel reads the builtin.

        MEASURED on BMG.  One kernel, two elections, both plain (set! (~ out i) <literal>):

            (when (= (to-int (get-local-id 0))      0) (set! (~ out 0) 11.0))   -> NOT taken
            (when (= (to-int (get-local-linear-id)) 0) (set! (~ out 1) 22.0))   -> taken once

        giving `BUFFER out: 0 22 2 3`.  A counting probe confirms it directly: with
        atomic-add! counting the threads that pass, (get-local-id 0) == 0 elects ZERO of 64
        threads while (get-local-linear-id) == 0 elects exactly one.

        THE VALUE PATH IS FINE -- only the comparison misbehaves.  The same probe wrote
        (to-float (get-local-id 0)) for the thread whose linear id is 5 and read back 5.

        NOT VISIBLE IN THE LLVM IR, which is what makes it nasty.  The two forms compile to
        structurally identical IR -- the same addrspace(1) builtin global, the same
        `extractelement <3 x i64> ..., i32 0`, the same `icmp eq i32 ..., 0`, the same branch.
        So the divergence happens AFTER LLVM IR: in the LLVM->SPIR-V translation or the -O3 pass
        that runs on that path.  Compare BUG's-worth of precedent in o3-strips-spirv-decorations:
        -O3 is already known to discard SPIR-V decorations and to need them re-attached after.

        CONTEXT-DEPENDENT, which is why it went unnoticed.  tests/spec/175-reductions/07 used
        this exact comparison (via when-thread-in-group-is) and PASSED on hardware -- its body
        reads get-local-linear-id, and something about that keeps the election honest.  Removing
        the read, or putting a second election in the same kernel, makes it fail.  So a spec can
        pass for a reason unrelated to the property it claims to test.

        WORKED AROUND, NOT FIXED.  Endeavour 175's when-thread-in-group-is now elects on
        (get-local-linear-id) instead, which is also the better spelling for a 1-D election --
        the flattened index is unambiguous whatever the workgroup's dimensionality.  ideal_001.md
        specifies the form as an implicit (when (= someId (get-local-id 0)) ...), so the doc
        wants amending too.  The underlying defect remains for any user who writes the
        comparison by hand.

        FOUND BY.  Endeavour 175 building grid-reduce-atomic!, whose leader election is exactly
        this shape.  The first multi-workgroup kernel in the endeavour accumulated NOTHING; the
        trail ran through the atomic, the reduction and the launch geometry before landing here.

[x] 080 FIXED -- A FLOAT ATOMIC MIN/MAX COULD NOT BE TRANSLATED TO SPIR-V AT ALL.  compile-to-spirv
        enabled SPV_EXT_shader_atomic_float_add unconditionally and
        SPV_EXT_shader_atomic_float16_add when needed, but float atomic MIN/MAX is a THIRD,
        separate extension -- SPV_EXT_shader_atomic_float_min_max -- which nothing requested.
        llvm-spirv then refused the module:

            Tool invocation failed: ... llvm-spirv.exe
            --spirv-ext=+SPV_EXT_shader_atomic_float_add ... exited with error code 18

        a message that names the extension which IS enabled and says nothing about the missing
        one, so it reads as a generic tool failure.

        FIXED by a predicate in the same shape as %ll-uses-fp16-atomic-fadd-p: scan the emitted
        .ll for `atomicrmw` and ` fmin `/` fmax ` on the SAME line and add the flag.  Narrow on
        purpose -- an INTEGER atomic min/max needs no extension and must not raise it.

        FOUND BY.  Endeavour 175 adding tests for the other two operators of grid-reduce-atomic!.
        Its legal set is exactly {+, min, max} because phase 2 is one native instruction, and
        until now only + was reachable: min/max were blocked FIRST by Crisp having no scalar
        min/max binop, and then by this.  Both halves are now covered on metal (specs 18 and 19,
        255 and -255).

        NOTE: this was reachable long before 175 -- any kernel calling (atomic-min! ...) on a
        float hits it.  082-atomics/05 and /06 use CELLS of int, which is why the suite never did.

[x] 081 FIXED -- reduce-warp DIFFERENTIATED TO THE IDENTITY -- analytical=1.0 where the hardware finite
        difference says 16.0 (the warp width).  A SILENTLY wrong gradient.

        MEASURED.  tests/spec/175-reductions/24 reduces a 4x16 matrix within each warp and writes
        the result back, so every element is counted once per lane of its warp:

            analytical=1.0   numerical=16.00003   diff=15.0000305

        1.0 is the derivative of the IDENTITY: the fan-out never happened.

        THE ASSUMPTION THAT FAILED, stated plainly because it was mine and it sounded right:
        reduce-warp is a MACRO expanding to a shuffle-xor butterfly, shuffle-xor carries an
        explicit VJP (173), therefore AD falls out for free.  It does not.  The expansion is an
        IN-PLACE mutation inside a loop --

            (dec-times-by-half+ (s warp/2) (set! v (+ (shuffle-xor v s) v)))

        -- and reversing that is not the same problem as reversing a single shuffle-xor.  Same
        family as BUG 073: a construct whose cross-thread behaviour lives in its EXPANSION rather
        than in a stated rule.

        WHY NOTHING CAUGHT IT.  Specs 03/04/05 exercise reduce-warp on metal but all carry a
        differentiate-skip for unrelated reasons, and every AD spec in the endeavour went through
        reduce-workgroup (which has its own VJP) or a bare shuffle.  reduce-warp's own AD had
        never been measured.

        FOUND BY.  Endeavour 175, adding COMPOSITION tests at Chris's request -- spec 23 chains
        reduce-warp into grid-reduce-atomic! and read 1.0 against a measured 16.0, which sent the
        question back to reduce-warp alone (spec 24).  Testing the rungs together found what
        testing them separately had not.

        LIKELY FIX, by the precedent this endeavour has already set twice: make reduce-warp an
        ANALYZED FORM with a stated VJP instead of a macro.  A warp all-reduce is a fan-in
        followed by a fan-out, so it is SELF-TRANSPOSING -- the backward pass is another
        reduce-warp on the adjoint, exactly as reduce-workgroup's is.  That also removes it from
        the list of constructs needing a package.lisp change, since an analyzer needs none.

        FIXED as predicted: reduce-warp is now an ANALYZED FORM carrying a stated VJP instead of
        a macro, so the backward walk applies a rule rather than reversing a butterfly.

            spec 24 (alone)     analytical=16.0  numerical=16.00003
            spec 23 (composed)  analytical=16.0  numerical=16.0

        active-threads is deliberately DROPPED in the backward: a partial reduction seeds the
        inactive lanes with the identity, so their adjoints are zero and reducing the adjoint
        across the full warp is still correct.

        CONSEQUENCE FOR THE FOLD-BACK: reduce-warp no longer needs a package.lisp change.  An
        analyzer is registered under both package symbols by name; only a MACRO needs the symbols
        to be identical.  That leaves when-thread-in-warp-is / when-thread-in-group-is as the
        only forms in this endeavour requiring one.

[x] 082 mem-fence IS REFUSED IN DIVERGENT CONTROL FLOW THOUGH IT IS NOT A COLLECTIVE -- but
        that check is LOAD-BEARING for sync-wait, so the fix is not a blanket exemption.

        %analyze-gpu-builtin routes :sync-workgroup, :sync-warp, :mem-fence and :sync-cluster
        through %warp-spec-check-sync, which -- outside a warp-specialization block -- handed all
        four to %tlc-check-not-divergent.  So a fence inside any thread-divergent conditional was
        refused with a claim that is FALSE for a fence:

            MEM-FENCE cannot appear inside a thread-divergent conditional ... It contains an
            internal sync-workgroup that would deadlock when only some threads enter the branch.

        mem-fence lowers to %ptx-membar-cta (PTX membar.cta) and %gen-spirv-memory-barrier
        (SPIR-V OpMemoryBarrier, CrossWorkgroup scope, AcquireRelease semantics).  Both are pure
        MEMORY fences ordering one thread's own accesses; neither waits for anyone, so there is
        nothing to deadlock.  The wording was inherited from %tlc-check-not-divergent, written
        for load-tile-at, which genuinely does contain an internal sync-workgroup.

        WHAT IT BLOCKED: publish-then-signal, the standard way to hand data between workgroups --
        store, fence, then bump a counter -- which is how the design doc writes
        grid-reduce-last-man! and the only correct place for the fence.  Hoisting it out of the
        election is a valid workaround but a worse one: every thread then fences to order a store
        only one of them performed.

        ATTEMPTED AND REVERTED.  Exempting :mem-fence from %warp-spec-check-sync fixes the
        symptom and breaks something real: sync-wait's lowering goes through the SAME check, and
        it was the only thing refusing an arrival-barrier WAIT inside a divergent conditional --
        which genuinely deadlocks.  118-async-misc/errors/02-arrival-sync-divergent caught it on
        the next negative run (274 -> 273), and the fact that that spec matches on the MEM-FENCE
        wording is itself the tell: the diagnostic is already attributed to the wrong construct.

        THE REAL FIX is to move the divergence check onto sync-wait, where convergence genuinely
        is required, and let the fence go free.  Left open rather than half-done.

        NOT BLOCKING grid-reduce-last-man!, which hoists the fence OUT of the leader election.
        Ordering survives because it is thread 0's OWN program order that carries it: its store
        precedes its fence precedes its atomic.  The other threads fence for nothing, which costs
        little and is honest.

        FIXED 2026-10-08 (endeavour 183) -- and the "ATTEMPTED AND REVERTED" diagnosis above was WRONG.
        Exempting mem-fence does NOT let a divergent sync-wait through: sync-wait expands to
        (progn (while ... (mem-fence)) (sync-workgroup)), and the trailing sync-workgroup is refused by
        the same check.  Re-tested: with the exemption, 118/02 still fails to compile.  What changed in
        August was the MESSAGE -- 118/02's CHECK-FAIL matched the borrowed MEM-FENCE wording, so the
        negative spec failed on text, not because the kernel compiled.  So no check had to move onto
        sync-wait.  The fix: %warp-spec-check-sync exempts the fences, and the barriers (sync-workgroup,
        sync-warp, sync-cluster) get their own, accurate message ("a barrier every thread of the
        workgroup must reach ... sync-wait ends in a sync-workgroup").  118/02 now matches that.  The
        last-man lowerings then fence in thread 0 only (release) and once in the elected workgroup
        (acquire): tests/spec/183-last-man-fence/.

[x] 083 FIXED -- make-scratch-* SILENTLY DISCARDED :address-space :global, so a "global" scratch
        buffer was allocated as PER-WORKGROUP local memory.

        Both branches of %scratch-tensor-canonical-spec ended with

            (append raw-spec '(:address-space :local :align :compact))

        with the address space hardcoded.  (make-scratch-vector float 4 :address-space :global)
        compiled, emitted metadata reading :address-space :local, and the L0 hoister allocated
        SLM -- one private copy per workgroup:

            // LOCAL scratch tensor: gv (rank=1, float, 4 elems, 16 bytes)
            zeKernelSetArgumentValue(kernel, 3, 16ULL, nullptr);

        MEASURED CONSEQUENCE: four workgroups each wrote a distinct partial and the workgroup
        that swept them saw ONLY ITS OWN -- `0 0 102 0`, where 102 was the sweeper's own value.
        No error, no warning; the reduction was quietly a quarter right.

        WHAT MADE IT CONFUSING: the atomic COUNTER in the same kernel is a CELL, takes
        %make-global-scratch-cell's separate path, gets real device memory and IS shared -- so
        the cross-workgroup ELECTION worked perfectly while the cross-workgroup DATA did not.

        THE HOISTER NEEDED NO CHANGE.  %l0-emit-global-scratch-tensor-arg already existed and the
        dispatch already routed a non-local tensor with a :size-expr to it (device memory plus the
        zero-initialised staging mirror from endeavour 166).  Only the analyzer dropped the key.

        FIXED by honouring :address-space, and refusing anything but :local / :global rather than
        downgrading.  The key is located by SEARCHING FOR IT, not by parsing a plist tail: the
        keyword tail starts at a different position per form, and a SYMBOLIC SIZE is itself a
        keyword, so scanning for the first keyword picks up :match-num-warps-per-workgroup.

        FOUND BY.  Endeavour 175's grid-reduce-last-man!, the first construct in Crisp needing
        cross-workgroup DATA rather than just a cross-workgroup counter.

[x] 084 FIXED 2026-09-22.  VERIFY-AUTODIFF BOUND EVERY IMPLICIT SCRATCH PARAM AS LOCAL, so any :global scratch
        buffer gets no device allocation and the launch dies
        with L0 0x70000001 (DEVICE_LOST) at zeCommandQueueSynchronize.

        BISECTED to one binding.  The same kernel, differing only by whether it declares
        (make-scratch-cell uint :address-space :global):

            with the cell:     FAIL  L0 error 0x70000001 in ZE-COMMAND-QUEUE-SYNCHRONIZE
            without the cell:  PASS  analytical=1.0 numerical=1.0000019

        No election, no barriers, no reduction involved in the failing case -- a bare kernel that
        allocates the cell, bumps it once, and atomically accumulates into its output.

        NOT the compiler.  The differentiated kernel BUILDS cleanly and its _GRAD body is correct
        on inspection (the VJP replaced the construct; the backward contains no replayed election
        and no atomics).  The failure is in the runner's handling of the implicit parameter.

        TWO HARNESS GAPS WERE FIXED ON THE WAY HERE and are worth distinguishing from this one:
        BUG 047 (a scratch CELL run through the tensor spec builder) was a real COMPILER bug, and
        tests/run-specs.lisp's %vad-read-implicit-params had no case for a UINT element type.
        Both are fixed; this remains.

        BLOCKS.  tests/spec/175-reductions/26 -- the VJP of grid-reduce-last-man!, which needs a
        global uint cell for its ticket counter, so the construct's derivative cannot be measured
        against a finite difference at all until this is fixed.  The spec keeps its COMPILE-WITH
        passes (the backward kernel builds) but its NUMBER is unverified, which given this
        endeavour's history -- three constructs that compiled and returned wrong gradients
        silently -- is not a comfortable place to leave it.

        SCOPE CORRECTED, AND ROOT CAUSE FOUND (2026-09-22).  Filed first as "a global scratch
        CELL", which was too narrow -- I had bisected a kernel that happened to use a cell and
        stopped there.  A kernel with a global scratch VECTOR and no cell at all (spec 31, the
        grid-reduce-second-stage! VJP) fails identically, so the trigger is the ADDRESS SPACE,
        not the shape.

        THE CAUSE IS IN THE HARNESS, in %vad-bind-implicit-param (tests/verify-autodiff-runner.lisp,
        ~line 718).  Its dispatch branches ONLY on :arg-width -- 3 / 6 / 9 to cell / vector /
        matrix -- and every branch calls a bind-LOCAL-scratch-* function.  There is no
        address-space test anywhere in it; its own docstring says so outright ("Everything else is
        a local scratch tile, dispatched on its physical width").  A :global scratch buffer is a
        real ptr addrspace(1) parameter that needs a device allocation, so binding it as SLM hands
        the kernel a bogus global pointer and the first write faults.  That single cause explains
        both the cell and the vector observation.

        THE METADATA FOR A FIX ALREADY EXISTS.  The metacrisp implicit-param record carries the
        address space explicitly -- BUG 083's fix is what put it there:

            :implicit-params ((:name "gv_from_diff_second_stage_2"
                               :type (tensor float 1 :global :compact :last)
                               :size-expr 8 :address-space :global :range (0 5))
                              (:name "sv_from_diff_second_stage_1"
                               :type (tensor float 1 :local :compact :last)
                               :size-expr 4 :address-space :local :range (6 11)))

        So the fix is a branch on (getf p :address-space): allocate device memory of
        size-expr * elem-bytes and bind pointer + descriptor, as the L0 hoister's
        %l0-emit-global-scratch-tensor-arg already does, instead of binding SLM.

        WHY IT MATTERS MORE THAN ONE SPEC.  Every stage-2 reduction needs global scratch by
        nature -- that is what makes it cross-workgroup.  So as long as this stands, NO grid-level
        reduction can have its gradient measured against a finite difference, and this endeavour
        has already produced three constructs (BUG 073, 077, 081) that compiled clean and returned
        silently wrong gradients.  Compile-only AD specs would have certified all three.

        THE FIX HAD TWO HALVES, and the second was only visible once the first worked.

        (1) BIND BY ADDRESS SPACE.  tests/run-specs.lisp's %vad-read-implicit-params read the
            address space from the metacrisp and then DROPPED it when building the plist, so the
            binder never had it.  Carry it through, and dispatch in %vad-bind-implicit-param to
            new l0-bind-global-scratch-{vector,cell}-arg, which allocate real shared memory and
            pass a POINTER where the local path passes a null value plus a byte size.

        (2) RE-ZERO BEFORE EVERY LAUNCH, not once at bind time.  With (1) alone, spec 26 went
            from DEVICE_LOST to a perfect analytical=1.0 against a numerical of exactly 0.0.
            The cause is that grid-reduce-last-man!'s ticket counter is STATEFUL ACROSS
            DISPATCHES: zero it once and the first launch elects correctly, but VERIFY-AUTODIFF
            re-launches the forward kernel once per finite-difference probe, and on every later
            launch the counter starts at num_groups, nobody draws the winning ticket, and the
            answer is never stored.  Every probe read back the unperturbed buffer, so the
            numerical gradient was 0.  %vad-zero-global-scratch now runs from launch-kernel-1d.

        WORTH KEEPING.  Both failure modes -- a wrong address space and stale scratch -- present
        as a CLEAN-LOOKING NUMBER rather than an error, and the second one produced a gradient
        pair (1.0 vs 0.0) that reads exactly like a compiler bug in the VJP.  It was not; the VJP
        was right and the forward was not being re-run.

        MEASURED AFTER THE FIX.  175/26 (last-man) analytical=1.0 numerical=1.0 diff=0.0;
        175/31 (second-stage) analytical=1.0 numerical=1.0 diff=0.0; all seven VERIFY-AUTODIFF
        specs in 175 pass, and the pre-existing five are unchanged.

        WHAT IT CAUGHT IMMEDIATELY.  With the harness working, grid-reduce-second-stage! was
        found to be differentiating to a SILENT ZERO GRADIENT (analytical=0.0, numerical=1.0) --
        no VJP was registered and nothing had complained.  That is the fourth instance of the
        BUG 073/077/081 pattern in this endeavour and it would have shipped.

        FOUND BY.  Endeavour 175, writing the AD spec for grid-reduce-last-man!.

[x] 085 FIXED 2026-09-22.  ANF LIFTS AN ATOMIC'S PLACE INTO A TEMP unless the operator is named
        in one list in anf-transform.lisp, and a VJP that then cannot find its target DECLINES,
        which is indistinguishable from a gradient of zero.

        SYMPTOM.  atomic-binop! with #'+ returned analytical=0.0 against a numerical 1.0.  No
        error, no warning.  The fifth silent-zero-gradient of endeavour 175 after 073, 077, 081
        and grid-reduce-second-stage.

        TWO WRONG THEORIES, both discarded by measurement rather than by reading code:

          * "the VJP is not registered" -- but errors/11's non-+ refusal is raised from that very
            function and fires correctly, so it was demonstrably running;
          * "ATOMIC-BINOP! is missing from autodiff.lisp's primal-replay write-set lists" --
            true, and it WAS missing, but adding it changed nothing.  Kept regardless, because
            being absent from those lists makes a write look like a read.

        WHAT SETTLED IT.  A control probe first: atomic-add! with an identical let-bound symbol
        delta measured 1.0 through the SAME helper (%175-vjp-atomic-linear) on the same path,
        which cleared the rule and its symbol path.  Then one debug log line printed the form the
        VJP was actually handed:

            (ATOMIC-BINOP! %ANF-T-4 #'+ CONTRIB)

        ANF had hoisted the place (~ out 0) into a temp.  %175-atomic-place-parts finds no target
        symbol in %ANF-T-4, so the VJP returned nil -- declining, by design, rather than guessing
        -- and with no rule left the accumulation contributed nothing.

        CAUSE.  anf-normalize dispatches to %anf-normalize-atomic, which preserves the place, ONLY
        for operators named in an inline list: ATOMIC-ADD! SUB! INC! DEC! MIN! MAX! XCHG! SET!.
        Anything else falls to the generic branch, which ANFs every argument including the place.

        FIX.  Added ATOMIC-CAS!, %ATOMIC-CAS-OK! and ATOMIC-BINOP! to that list.
        %anf-normalize-atomic needed no change -- it already accepts a place plus any number of
        trailing arguments.  Measured after: analytical=1.0 numerical=1.0 diff=0.0.

        THE GENERAL LESSON, worth more than the fix.  A NEW OPERATOR THAT WRITES TO A PLACE NEEDS
        THREE REGISTRATIONS, not one, and only the first announces itself when missing:

          1. the expression analyzer -- omit it and you get "Unsupported form", loudly;
          2. anf-transform.lisp's atomic place list -- omit it and its VJP silently declines;
          3. autodiff.lisp's replay write-set lists -- omit it and a write is read as a read.

        Only (1) fails loudly.  (2) and (3) fail as a plausible number.

[ ] 086 THE AD REPLAY LISTS NAME "ATOMIC-EXCHANGE!", WHICH IS NOT AN OPERATOR CRISP HAS.

        %ad-replay-fill-targets and %ad-replay-read-syms (src/autodiff.lisp ~5276 / ~5332) both
        list "ATOMIC-EXCHANGE!".  The operator Crisp actually registers is ATOMIC-XCHG!, with
        ATOMIC-SET! as its alias (see the registration table in src/analysis/ops.lisp ~810).
        Neither real name appears in either list, so an exchange would be misread as a READ of
        its place -- exactly the mechanism of BUG 085.

        LATENT, NOT ACTIVE.  It cannot bite today because atomic-xchg!'s and atomic-set!'s VJPs
        refuse outright, so neither ever reaches the replay machinery.  It becomes live the moment
        anyone gives either operator a real derivative.

        NOT FIXED DELIBERATELY.  Adding the right names changes replay behaviour for two shipped
        operators, which wants its own spec rather than a drive-by edit inside an unrelated
        endeavour.  Noticed while adding ATOMIC-BINOP! to the same two lists for BUG 085.

[ ] 087 THE "ATOMICS ON :GLOBAL MAKE A FUNCTION GRID-LEVEL" RULE IS NOT ENFORCED.

        The design doc states it plainly (see tests/spec/175-reductions/atomic-excerpts.md, the
        'atomics and grid level operations' section): "Using any atomic operation on :global
        memory makes the containing function or macro into a grid level operation.  The compiler
        will emit an error if attempted in the thread level context of a def-function.  Use
        def-grid-function instead."

        IT DOES NOT.  Measured:

            (def-function thread-level-abuse (v x)
              (declare #'(vec-t float => float))     ; vec-t is :address-space :global
              (atomic-add! (~ v 0) x))

        compiles cleanly, exit 0, no warning.  A plain def-function performing a global atomic is
        accepted where the doc promises refusal.

        SCOPE.  All eight shipped atomics (add/sub/inc/dec/min/max/xchg/set).  PRE-EXISTING --
        found while checking whether endeavour 175's new atomic-cas! / atomic-binop! needed a
        grid-level registration, not caused by them.

        atomic-binop! IS refused there, but ACCIDENTALLY and with a misleading message.  Its
        bounded-retry expansion calls get-global-linear-size, which is kernel-only, so the user
        sees "GPU built-in 'GET-GLOBAL-LINEAR-SIZE' is only valid inside a kernel (dispatch
        context)" -- true, but it names an internal detail of an expansion the user never wrote
        rather than the rule they broke.  Right outcome, wrong reason, and it would stop being
        the right outcome if the bound were ever derived some other way.

        WHY IT MATTERS rather than being a docs nit: a def-function is thread-level, so nothing
        establishes that the containing dispatch is a grid operation.  The declaration exists so
        the hoisting code and the uniformity analysis know what they are looking at, and both are
        silently working from the wrong premise for any kernel that reaches a global atomic
        through a helper.

        EITHER the check gets implemented, OR the doc's paragraph is wrong and should be corrected
        -- this is on the 'implemented/partial/not-implemented emoji' pass either way.  Note the
        same excerpt marks atomic-binop! and atomic-op! with an implemented tick, and neither
        existed before 2026-09-22 (atomic-op! still does not).

[x] 088 FIXED 2026-09-22.  mem-fence HAD A DIFFERENT SCOPE ON EACH BACKEND, and grid-reduce-last-man! depends on the
        stronger one.  PTX is too weak.

            SPIR-V  %gen-spirv-memory-barrier  -> __spirv_MemoryBarrier(1, 520)
                    MemScope = CrossWorkgroup(1), Semantics = AcquireRelease | CrossWorkgroupMemory
                    == DEVICE scope.  Correct.

            PTX     %ptx-membar-cta            -> llvm.nvvm.membar.cta -> `membar.cta`
                    == CTA / WORKGROUP scope.  Too weak.

        Both sites in src/codegen.lisp (~3858 and ~3970) dispatch :mem-fence to those two, so the
        same Crisp operator means device-scope on one backend and workgroup-scope on the other.

        WHY IT MATTERS.  grid-reduce-last-man! publishes a per-workgroup partial into global scratch
        and then bumps a ticket counter, and the workgroup that draws the last ticket sweeps every
        OTHER workgroup's partial.  That is a cross-workgroup publication, so the fence between the
        store and the counter bump has to order the store for the whole DEVICE.  membar.cta orders it
        only within the storing CTA, which is precisely not the thread that will read it.

        THE EMITTED PTX IS OTHERWISE CORRECT, which is what makes this subtle -- the ordering
        survived the lowering, only the scope is wrong:

            st.global.b32        [%rd36], %r42     ; publish this workgroup's partial
            membar.cta;                            ; <-- should be membar.gl
            atom.global.add.u32  %r43, [%rd19], 1  ; bump the ticket

        FOUND BY INSPECTION, NOT BY A TEST, and no test would have found it: NVIDIA global writes
        land in a device-coherent L2 and the atomic acts as a de facto ordering point, so the kernel
        would very likely produce the right answer anyway.  It would pass, by luck, and the luck
        would be a property of the cache hierarchy rather than of the memory model.

        THE BMG RESULTS ARE NOT AFFECTED and remain valid evidence -- SPIR-V already fences at
        CrossWorkgroup scope.  This is a PTX-only defect.

        FIX.  New %ptx-membar-gl emitting llvm.nvvm.membar.gl, and the live
        generate-node-ir (semantic-gpu-builtin) -- the SECOND of the two defmethods in codegen.lisp;
        the first sits inside a #| |# block -- extracted verbatim with that one call substituted in
        its :mem-fence branch.  %ptx-membar-cta is deliberately LEFT IN PLACE to serve a scoped
        fence later.  Verified in the emitted PTX:

            st.global.b32        [%rd36], %r42     ; publish this workgroup's partial
            membar.gl;                             ; DEVICE scope
            atom.global.add.u32  %r43, [%rd19], 1  ; bump the ticket

        MY OWN "LIKELY FIX" PARAGRAPH HERE WAS WRONG and is replaced.  It claimed widening the fence
        would trade correctness in last-man against cost in the async-tile code, and that a scoped
        (mem-fence :workgroup / :device) was therefore the better answer.  That was speculation.
        Grepping for the actual users refuted it -- there are three, and ALL THREE are
        cross-workgroup:

          * sync-wait (src/macros.lisp) spins on a :global counter that OTHER workgroups increment
            via sync-arrive, so it was under-fenced on PTX too -- a second latent defect this fixes;
          * grid-reduce-last-man! publishes a partial that a DIFFERENT workgroup sweeps;
          * grid-reduce-second-stage! exists to consume another LAUNCH's data.

        No async-tile code uses mem-fence at all.  So there was no trade-off to weigh and no scope
        parameter needed -- raising PTX to match SPIR-V's documented CrossWorkgroup semantics is
        simply the bug fix.  A stronger fence cannot break correctness either, only cost.

        VERIFIED.  Unit 341/341, E2E default 1256/1256, negative 280/280.  087-gpu-builtins 21/21
        and 118-async-misc 5/5 were checked first as the fence-sensitive directories.  No spec
        validator asserted on `membar.cta`, and the SPIR-V path is untouched, so BMG is unchanged.

        FOUND BY.  Endeavour 175, inspecting the PTX of the new CUDA twins (spec 42) BEFORE renting
        an NVIDIA box -- the compile-time check the rental was supposed to depend on.

[x] 089 FIXED (0.5 prep, 2026-11-15) -- LIBDEVICE IS LINKED WHOLE AND NEVER DEAD-STRIPPED, so one unlowerable intrinsic in a
        function nobody calls makes the entire module unloadable.

        SYMPTOM.  On an H100 pod run, four specs failed at RUNTIME with "a PTX JIT compilation
        failed" -- 122-ffi/07-ffi-libdevice, 128-transcendentals/13-sin-ptx-metal,
        128-transcendentals/14-sin-fast-ptx-metal, 170-hardware-supported-math-ops/43-approx-metal-cuda.
        The .cu compiled fine (nvcc OK); the driver rejected the PTX module.

        ptxas NAMES IT EXACTLY:

            ptxas 13-sin-ptx-metal.ptx, line 10; fatal : Parsing error near '.nvvm': syntax error

        and line 10 is

            .extern .func (.param .b32 func_retval0) llvm.nvvm.tanh.approx.f32

        An NVVM intrinsic emitted as an EXTERN CALL instead of being lowered to the
        tanh.approx.f32 instruction.  `.nvvm` is not a legal PTX identifier, so ptxas rejects the
        whole file and the driver's JIT fails.

        THE CHAIN.  The module carries 370 FUNCTIONS -- essentially all of libdevice -- for a
        kernel whose only transcendental is sin.  They are all `.visible`, so nothing can dead-strip
        them.  One of those never-called functions, __nv_fast_tanhf (line 3027), uses
        llvm.nvvm.tanh.approx.f32, which this LLVM's NVPTX backend does not lower.  The code never
        executes; ptxas parses the file regardless.

        NOT AN ARCH MISMATCH.  The module is .version 7.0 / .target sm_80, and tanh.approx.f32
        needs PTX ISA 7.0+ and sm_75+, so it is legal for this target.  The backend simply did not
        lower the intrinsic.

        LIKELY FIX, and it is what nvcc and clang both do after linking libdevice: run `internalize`
        keeping only the kernel entry points, then `globaldce`.  That drops all 370 unused libdevice
        functions, so __nv_fast_tanhf never reaches PTX -- and the emitted modules get dramatically
        smaller as a side benefit.  (As always, treat this fix line as a hypothesis: the OBSERVATION
        above is measured, the remedy is not yet tested.)

        WHY IT PASSED THE DAY BEFORE is NOT established and is deliberately not guessed at here.
        The libdevice file on the pod is dated Feb 2025, so it is not a new toolkit.  Candidates
        worth checking: whether the opt pipeline's internalize/DCE behaviour changed, and how
        `.target` is selected.

        WHY NO LOCAL RUN CATCHES IT.  All three directories pass on the BMG box (81 specs) because
        nothing there JITs the PTX -- Crisp only GENERATES it.  This class of defect is invisible
        without NVIDIA hardware, which is the argument for the pod run rather than against it.

        NOT ENDEAVOUR 175.  No reductions, atomics, fences or CAS are involved; the failures are
        confined to the libdevice link path.

        FOUND BY.  Reading the emitted PTX on the pod -- four ssh round-trips and one compile, no
        suite run.

        FIXED 2026-11-15 (0.5 prep, with --link-bitcode=, the compile API's way to pass a .bc).  The
        LIKELY FIX above was right, and it was worse than recorded: with CUDA 12.8's libdevice the
        stock PTX failed ptxas at sm_80 AND sm_75 (the stock .version was 6.3 at sm_75), so EVERY
        PTX transcendental module was unloadable, CLI included.  %link-bitcode-file (main.lisp)
        now, after LLVMLinkModules2: gives every function the library defined internal linkage;
        deletes, to a fixpoint, every function the link added that nothing uses; and restores the
        module's own data layout (Crisp's modules have none; libdevice's changed -O3's choices in
        unrelated kernels).  Measured: a softplus kernel (exp + log) 882 KB / 379 functions / ptxas
        FAIL -> 23.5 KB / no __nv_ left / ptxas OK at sm_75 and sm_80; a kernel with no
        transcendental linked against libdevice is byte-identical to one compiled without it (CLI
        cold and API warm).  Metal: the Colab T4 GELU cell of notebooks/crisp-gpu-intro.ipynb.
        Evidence: put_temp_files_here/libdevice/ (internalize.lisp twin, residue.lisp).

[x] 090 LAZY &optional / &key FUNCTION VARIANTS ARE ANALYZED BUT NEVER CODE-GENERATED -- the call
        CLOSED 2026-10-13 (housekeeping review): the fix below is folded (%generate-lazy-variant-ir, %lazy-variant-name in src/); 016/07-10 run on metal in the E2E suite.
        is emitted against a bare `declare`, the SPIR-V carries an unresolved Import, and the
        compiler exits 0.

        SYMPTOM.  `(def-function add-k (x &optional (k 3.0)) (declare #'(float &optional float => float)) (+ x k))`
        called from a kernel as `(add-k 1.0)`:

            define void @add_k_noout(...)
            declare float @add_k_float_float(float)          ; <-- never defined

        and in the final SPIR-V:

            Decorate 4 LinkageAttributes "add_k_float_float" Import

        Level Zero cannot link that.  No error, no warning, exit 0.

        SCOPE.  Every &optional / &key function that is actually CALLED.  Not specific to &out,
        scratch, or GPU built-ins (the probe above has none of them).  All four 016-advanced-signatures
        specs with call sites (01, 03, 04, 06) show the same `declare` in their IR.  They pass because
        they carry no validator and no hoist -- "compiles" is the whole assertion.  016/02 has no
        kernel, so nothing is instantiated at all.

        NOT THE EXE.  The in-process path run-specs uses (compile-module) produces the same IR.

        MECHANISM (measured with :info logging).  The variant IS instantiated, in PASS 2, while the
        kernel is analyzed: "Found generic function ADD-K" -> "Lazy Instantiating ADD-K_float" ->
        "Registering Lazy Signature".  `instantiate-generic-function` (src/environment.lisp:184)
        calls `internal-compile-function`, which returns the analyzed blueprint AST -- and the AST is
        dropped.  IR is only generated for top-level forms.

        NOT A REGRESSION.  The original commit 96393669 (2025-12-27, "&optional, &key, and default
        args for optional") has the same shape: instantiate never generated IR.  The feature has
        never worked end to end.

        LIKELY FIX (hypothesis, untested).  Templates face the identical mid-analysis instantiation
        and get it right: type-checker.lisp hands `*template-instantiator-fn*` a
        `compile-toplevel-form` callback.  Do the same here -- synthesize a plain def-function form
        for the variant (explicit params plus the `let*` of defaults instantiate already builds) and
        push it through compile-toplevel-form.  Watch the NAME: the signature is registered as
        `ADD-K_float`, and the call site mangles it again with the argument types
        (`add_k_float_float`); the generated function must carry the name the call emits.

        FOUND BY.  Endeavour 176 Phase 0, trying `(make-scratch-vector ...)` as an &optional /
        &key default.  Probes: put_temp_files_here/176/p1a, p1b, p1e, p1g, t090.lisp.

        EXPERIMENT 2026-09-30 (put_temp_files_here/176/t090b.lisp, a wrapper, not a patch): handing the
        analyzed variant AST to generate-llvm-ir (builder insertion point saved/restored) DOES produce
        a defined function with the name the call site emits (`define float @add_k_float_float`).
        It also exposed two more defects that the missing codegen had been hiding:

        (a) NO MEMOIZATION.  The variant's signature is registered under its MANGLED name
            (ADD-K_int), but calls look up the BASE name (ADD-K), find nothing, and re-instantiate --
            every call site re-analyzes the variant.  Harmless while nothing was generated; with
            codegen the second copy collides (`declare i32 @add_k_int_int.1`).

        (b) KEYWORD CALL SHAPES COLLIDE.  mangle-function-variant-name (src/mangling.lisp:148) joins
            only the parameter TYPES.  bind-keyword-args builds (X _K0:keyword BY:int) for `:by 3` and
            (X _K0:keyword PLUS:int) for `:plus 5` -- both mangle to SCALE_int_keyword_int.  So simply
            memoizing on that name would silently run the :by variant for a :plus call.  The name must
            encode WHICH keys were supplied (in call order).

        FIX (drafted 2026-09-30 in overlays/crisp-compiler-overlay.lisp, pending review + fold):
        %generate-lazy-variant-ir (codegen the analyzed AST, builder saved/restored, no-op without a
        module); %lazy-variant-already-generated + %lazy-variant-llvm-name (reuse only if THIS module
        already holds a DEFINED function for the variant); %lazy-variant-name (keyword placeholders
        mangle to key-<name>, e.g. SCALE_int_key-by_int); modified instantiate-generic-function.
        016/07 `10 6 12 103`, 016/08 `0 3 9 31` on BMG; 016/01-06 now DEFINE every variant.
        Full suite (092+093+090+091 overlay): unit 341/341, E2E 1277/1277, negative 282/282.

        FOLLOW-ON, not this bug: a SCRATCH default in a lazily generated variant, e.g.
        `&optional (sv (make-scratch-vector ...))`, now fails LOUDLY (it used to miscompile silently):
        "Missing implicit argument SV_FROM_GRID_SUM_OPT_1".  The variant's implicit scratch param
        never reaches the kernel signature, because the Pass-1 scanner that builds kernel signatures
        runs before the variant exists.  Same scan-timing problem as endeavour 176's grid-reduce!
        scratch defaults.  Probe: put_temp_files_here/176/g-p1a-optional-default.crisp.


[x] 091 PARAMETERS AFTER `&out ... &optional` ARE TREATED AS &out, contradicting the design doc.
        CLOSED 2026-10-13 (housekeeping review): the fix below is folded into src/ (analyze-environment-from-spec); 016/09-out-then-optional-metal is in the E2E suite.

        SYMPTOM.

            (def-function my-grid-sum (contrib &out out &optional (sv (make-scratch-vector ...)))
              ... (grid-reduce-atomic! #'+ contrib 0.0 out :local-scratch-vec sv))

        called WITH an explicit `sv`:

            Illegal access: Cannot read from Output Parameter 'SV'. Output parameters are write-only.

        docs/chapters/05_return_storage_handle_pattern_out/00_intro.md:64 says the opposite:
        "Following `&out` there can be `&optional` and then `&key` paramters, these are NOT
        considered to be `&out` parameters."

        SCOPE (measured 2026-09-29): only STORAGE-HANDLE optionals.  An `int` optional after &out,
        passed explicitly, is read without complaint; a `vector` optional is refused (probe
        put_temp_files_here/176/p091.crisp).  &key after &out is untested -- probably the same.
        016/06-mixing uses &out plus keys; its variants are never generated (090), so fixing 090
        may surface this there.  Lock-down: 016/09-out-then-optional-metal.crisp.

        CAUSE (read 2026-09-30).  The lambda-list parser in src/environment.lisp (~line 715) gives every
        normal parameter `:kind (cond (out-start :out) (t :in))` -- once &out has been seen, EVERY
        later positional parameter is :out, including those after &optional.  &key parameters are
        built by a separate branch with `:kind :in` hard-coded, which is why keys are unaffected.
        Only a storage-handle read trips the write-only check, which is why an `int` optional passes.
        Likely fix: `:out` only when out-start is set AND neither optional-start nor key-start is.
        FIX (drafted 2026-09-30 in the overlay, pending review + fold): exactly that, in a copy of
        analyze-environment-from-spec.  016/09 `100 11 42 3` on BMG.  Full suite as for 090.

        FOUND BY.  Endeavour 176 Phase 0, probe put_temp_files_here/176/p1f.


[x] 092 `(and X Y)` LEAVES ITS RESULT UNSTORED WHEN X IS FALSE -- -O3 then deletes X outright.
        CLOSED 2026-10-13 (housekeeping review): the IF-analyzer fix below is folded into src/; 006/07-10 (metal) and 006/and-result-stored.unit.lisp guard it.
        Silent wrong answers, including in the tile bounds checks.

        SYMPTOM.  `(if (and (> a b) (< a 10.0)) 1 0)`.  Unoptimized IR:

            %if_result = alloca i32
            br i1 %ifcond, label %then, label %else
            then:  ... store i32 %bool_ext5, ptr %if_result
            else:  br label %ifcont                          ; nothing stored
            ifcont: %if_res = load i32, ptr %if_result        ; undef when X is false

        After -O3 the whole `and` is just `(< a 10.0)` -- the (> a b) test is gone.

        MECHANISM (measured -- CORRECTED 2026-09-29).  Crisp uses CL's `and`.  In the running
        compiler it macroexpands to a TWO-armed `(IF X Y)` -- no else at all (the debug log's
        "ANALYZE-EXPR MACRO: (AND (> A B) (< A 10.0)) -> (IF (> A B) (< A 10.0))").  An earlier
        draft of this entry said `(IF A (AND B) NIL)`; that came from a truncated REPL print and was
        wrong.  `analyze-if-expression-impl` (src/analysis/control.lisp:1301) gives an IF with no
        else no else branch, so a VALUE IF's false path never stores its result -- whereas in CL
        `(if x y)` means `(if x y nil)`: the false path has a value, and it is false.  (An explicit
        NIL else hit the same hole: `nil` analyzes to void, and ensure-branch-compatibility
        documents the void path as "left undef by codegen".)  `or` expands to
        `(LET ((g A)) (IF g g B))`, which has a real else, so a bare `or` is fine.

        SCOPE -- SHIPPED FEATURES, CONFIRMED ON METAL.  `%tlc-all-in-bounds-form` (control.lisp:598)
        builds the per-dimension bounds check as `(and (< src[k] extent[k]) ...)` for every rank >= 2,
        at five call sites: load-tile-at, store-tile-at, load-tile-coords.  Probe: 4x4 V (0..15),
        2x2 `load-tile-at` at absolute (3 3), `:identity 99`.  Correct is `15 99 99 99`.  BMG:

            BUFFER out: 15 99 0 0

        At -O3 the row check survives, but its false path is reduced to `llvm.assume(col >= extent)`
        with NO identity store -- O3 treats the path as undefined because it reads the uninitialised
        slot.  Out-of-bounds-ROW elements keep whatever was in local memory.  (The predicted
        out-of-bounds READ did not happen; the missing FILL did.)

        WHY NOTHING CAUGHT IT.  With the default identity 0 and a freshly zeroed scratch buffer, the
        stale value IS 0.  It bites with a non-zero identity, or when a tile buffer is reused (a K
        loop) and a ragged tile inherits the previous tile's data.  Not yet checked: tile-stride /
        matrix-multiply-tile-stride ragged edges individually; CUDA (same front end, presumably
        affected).

        FIX (drafted 2026-09-29 in overlays/crisp-compiler-overlay.lisp, pending review + suite).
        Change the IF analyzer, not `and`: a MISSING or NIL else of a value IF is false -- an int 0
        literal, promoted to THEN's type by ensure-branch-compatibility -- when THEN is a scalar that
        promotes with int.  Statement IFs (void THEN) and non-scalar THENs are unchanged.  (The
        first draft keyed on a WRITTEN nil, `(length expr) > 3`, and did nothing, because the
        expansion writes none.)  All 006/07-10, the unit test and 111/21-25 pass on BMG with it.
        Still to check: whether the `crisp.compiler::cond` quirk (a clause with only a test drops
        its value) is the same root.
        FULL SUITE with the overlay fix (2026-09-29, BMG): unit 341/341, negative 282/282, E2E
        1273/1277 -- the 4 failures are exactly the not-yet-fixed 090/091/093 lock-down specs
        (001/05, 016/07-09).  The --differentiate / --single-pass phases are left to CI.

        FOUND BY.  Endeavour 176 multi-value probe (the argmax combiner uses `(or ... (and ...))`),
        then Phase 0.  Probes: put_temp_files_here/176/p2b-and.crisp, and-probe.O3.ll,
        p3-ragged-2d.crisp (+ .O3.ll, p3.run.out).


[x] 093 AN IF WHOSE BRANCHES EACH RETURN MULTIPLE VALUES IS TYPED AS ITS FIRST VALUE ONLY --
        CLOSED 2026-10-13 (housekeeping review): the fix below (%if-result-llvm-type, src/codegen.lisp) is folded; 001/05-mv-return-per-branch-metal guards it.
        llvm-as rejects the module.

        SYMPTOM.

            (def-function pick (va ia vb ib)
              (declare #'(float ulong float ulong => float ulong))
              (if (> va vb) (return va ia) (return vb ib)))

            llvm-as: ...:450:7: error: value doesn't match function result type '{ float, i64 }'
              ret float %if_res

        Both branches build the correct `{ float, i64 }` (%mvr_val_0 / %mvr_val_1), but the IF's
        result slot is `%if_result = alloca float` -- sized from the first value only.

        LOUD, at least: compilation fails (exit 1).  Workaround: one `(return (if ..) (if ..))` at
        the tail.

        MECHANISM (measured 2026-09-30, put_temp_files_here/176/t093.lisp).  Analysis is right: both
        branches are SEMANTIC-EXPLICIT-RETURN of type (FLOAT ULONG), and ensure-branch-compatibility
        unifies the IF to (FLOAT ULONG).  CODEGEN is wrong: the semantic-if method (codegen.lisp
        ~2447 alloca, ~2491 load) maps the node type with crisp-type-to-llvm-type, which reads the
        multi-value LIST as a single spec and returns `float`.  get-llvm-return-type -- what the
        multi-value `return` itself uses -- gives the correct `{ float, i64 }`.

        TELLING THE CASES APART.  An IF's type may be a symbol (int), a compound spec
        ((tensor ...), (cell ...)), or a multi-value list.  valid-type-p separates them: T for
        int, (int), (tensor ...), (vector ...), (cell ...); NIL for (float ulong), (int int).
        Proposed rule: a list of length > 1 that is NOT itself valid-type-p but whose elements
        all are -> get-llvm-return-type; anything else -> crisp-type-to-llvm-type as today.

        RELATED HAZARD, not this bug: (if c (return a b) 5) -- a multi-value branch against a scalar
        one -- goes down ensure-branch-compatibility's promotion path on the FIRST value and
        silently drops the second.  Probably wants a loud error.  Untested.

        FIX (drafted 2026-09-30 in overlays/crisp-compiler-overlay.lisp, pending review + fold):
        %if-result-llvm-type (the rule above) used for the semantic-if slot alloca and merge load.
        001/05 on BMG: outv 1 3 1 3, outi 11 13 11 13.  Full suite with the 092 + 093 overlay:
        unit 341/341, negative 282/282, E2E 1274/1277 -- the 3 failures are exactly the unfixed
        090/091 specs (016/07-09).

        WHY IT MATTERS NOW.  Endeavour 176's dependent reductions take a multi-value combiner, and
        the natural way to write one (argmax) is exactly this shape -- as is the example in the
        design doc.

        FOUND BY.  Endeavour 176 probe (tests/spec/176-reduce-multi/01-probe-mv-binop-butterfly-metal.crisp,
        lines 38-40), reproduced in Phase 0: put_temp_files_here/176/p2a-if-mv-return.crisp.

[/] 094 MOST SYMBOLIC SCRATCH SIZES IN THE DESIGN ARE NOT IMPLEMENTED, AND GLOBAL SCRATCH ACCEPTS NONE.
        PARTIAL 2026-10-13 (housekeeping review): the rank-1 symbolic global-scratch part (%l0-emit-symbolic-global-scratch-arg) is folded into src/hoist-l0/main.lisp; the rest below is still open.

        THE DESIGN (tests/spec/074-scratch-tensor/scratch-tensor.md, lines ~50-62) names these
        :size-expr keywords: :match-workgroup-size, :match-num-workgroups, :match-total-threads,
        :match-warp-size, :match-warp-tile, :match-num-warps-per-workgroup, :match-total-warps, and
        :match-grid-size.

        THE L0 HOISTER (src/hoist-l0/main.lisp, %l0-scratch-symbolic-expr ~1555) resolves TWO, for
        LOCAL scratch only: :match-workgroup-size and :match-num-warps-per-workgroup.
        :match-num-workgroups is an explicit "not implemented yet" error (under :strided geometry
        the group count is computed at RUNTIME from zeDeviceGetProperties, so the group-count
        variable would have to be plumbed through the dispatch emitter); the rest fall through to
        "unknown symbolic :size-expr".  The CUDA hoister (src/hoist-cuda/main.lisp ~630) has the
        same :match-num-workgroups error.

        GLOBAL SCRATCH ACCEPTS NO SYMBOLIC SIZE AT ALL.  %l0-emit-global-scratch-tensor-arg
        (~1740) computes extents, length and byte size as Lisp numbers and emits literals, so

            (make-scratch-vector float :match-workgroup-size :address-space :global)

        fails with "Global scratch tensor gv_from_c57g_2 has non-integer :size-expr
        MATCH-WORKGROUP-SIZE" (probe put_temp_files_here/176/c57g.crisp).

        WHY IT MATTERS NOW.  Endeavour 176's implicit scratch cannot allocate grid-reduce-last-man!'s
        :global-scratch-vec, which needs one slot per workgroup: :match-num-workgroups is the right
        size, and even the bound last-man already guarantees (num_workgroups <= local_work_size, so
        :match-workgroup-size would do) is refused for global scratch.  175/57, 59, 60, 62 wait on it.

        LIKELY FIX (hypothesis): make the global-scratch argument emitter produce C++ EXPRESSIONS for
        rank-1 symbolic sizes, as the local path already does -- extents, length, byte size, the
        allocation and the zero-initialising staging copy -- in both hoisters.  :match-workgroup-size
        first; :match-num-workgroups once the group count is available to the emitter.

        FOUND BY.  Endeavour 176 implicit-scratch implementation, 2026-09-30.

        PARTIAL FIX (drafted 2026-09-30, overlays/hoist-l0/crisp-hoist-l0-overlay.lisp): rank-1
        SYMBOLIC sizes for GLOBAL scratch in the L0 hoister (%l0-emit-symbolic-global-scratch-arg),
        phrased as C++ expressions over the geometry constants like the local path.  The CUDA
        hoister already resolved symbolic global sizes from the declared local size.  175/57, 60,
        62 pass on BMG.  STILL OPEN: :match-num-workgroups (both hoisters) and the other design-doc
        sizes (:match-total-threads, :match-warp-size, :match-total-warps, :match-grid-size).

[x] 095 ONE-ARGUMENT MINUS, (- x), IS NOT IMPLEMENTED -- though the design doc uses it.
        CLOSED 2026-10-13 (housekeeping review): confirmed -- (- x) compiles, and (- (type-infinity float)) folds to ret float -inf (%analyze-sub-binary, src/analysis/ops.lisp).
        NOTE 2026-10-12: appears FIXED -- (- x) on a float compiles to fmul x, -1.0.  Confirm and close.

        SYMPTOM.  (- (type-infinity float)) -- or any (- x):

            Type mismatch for operator '-'. Cannot operate on FLOAT and NIL.

        The analyzer is generated by def-binary-op-analyzer (src/analysis/ops.lisp:31) and always reads
        a SECOND argument.  The design doc writes negation this way --
        chapters/07_crisp_types/17_def_setter.md: (set! (~x~ p) (- newVal)) -- and the 176 reductions
        doc negates (type-infinity T) with it.

        FIX (drafted 2026-09-30 in overlays/crisp-compiler-overlay.lisp, pending review + fold): the
        binary analyzer is kept under its own name (%analyze-sub-binary, same macro), and
        analyze-sub-expression sends the one-argument form to (* x -1).  Multiplying by -1 is exact
        IEEE negation -- -0.0 and infinities included, which (- 0 x) gets wrong for 0.0 -- LLVM lowers
        it to fneg, and AD already differentiates it.  046/05 (which needs it) passes on BMG.

        NOT DONE: a dedicated negation node (codegen fneg directly).  Not needed for correctness.

        FOUND BY.  Endeavour 176, spec 046/05, 2026-09-30.

[x] 096 THE ANF TRANSFORM MISSED CL:LET, SO (or X Y) CRASHED UNDER --differentiate.
        CLOSED 2026-10-13 (housekeeping review): the fix below (match LET by name in anf-normalize / flatten-anf-body) is folded into src/anf-transform.lisp; 006/09 differentiates in CI.

        SYMPTOM.  Any (or X Y) in a differentiated kernel (CI, 006/09):

            The value CRISP-LANGUAGE::%ANF-T-5 is not of type SEQUENCE

        CAUSE (backtrace, 2026-09-30).  CL's OR expands to (CL:LET ((#:g X)) (IF #:g #:g Y)).  anf-normalize
        (src/anf-transform.lisp:258) dispatched on (eq op 'let) -- Crisp's own LET, a different symbol -- so
        the CL:LET fell through to the function-call path and its binding list was lifted into a temp as if it
        were an argument.  %handle-value-let-backward then received (CL:LET %ANF-T-1 %ANF-T-2) and died in
        REMOVE-IF-NOT.  The scanner 100 lines later already matched LET by name; flatten-anf-body had the same
        EQ test.  Pre-existing, not from this week's IF changes: 006/09 was simply the first spec to
        differentiate an OR.  (AND was fine: it expands to IF.)

        FIX (drafted 2026-09-30 in the overlay): anf-normalize and flatten-anf-body match LET by name.  CL:LET
        is treated like Crisp's sequential let -- the same for one binding, and CL macro expansions do not rely
        on parallel binding.  006/09 passes under --differentiate.


[ ] 097 &optional / &key FUNCTIONS HAVE NO _GRAD COMPANION, so they cannot be differentiated through.
        NOTE 2026-10-13 (housekeeping review): the stopgap below (%lambda-list-generic-p, loud refusal) is folded into src/analysis/core.lisp; the GAP -- no _GRAD for &optional / &key variants -- remains, and 016/07-08 still skip under --differentiate citing it.

        SYMPTOM (CI --differentiate, 016/07-09): "Unsupported form 'ADD-K_GRAD' found in function body."

        CAUSE.  %pre-register-differentiable-fns registered every def-function as differentiable, generic ones
        included, so the kernel's backward walk emitted a call to <name>_GRAD.  But compile-def-function skips
        a generic function entirely -- forward AND its _GRAD companion -- and variants are instantiated lazily
        with no _GRAD.  Not a regression: before BUG 090 these specs could not even run forward.

        STOPGAP (drafted 2026-09-30 in the overlay): generic functions are not registered as differentiable
        (%lambda-list-generic-p).  A call that needs a gradient now fails LOUDLY -- "Function ADD-K is not
        differentiable" -- instead of naming a function that never existed.  Integer data is differentiated
        too (since endeavour 085), so 016/07 and 016/08 are active and carry
        SKIP-WITH[--differentiate] naming this bug; 016/09 passes.

        REAL FIX (not started): a lazily instantiated _GRAD per variant, mirroring the forward instantiation
        (BUG 090's machinery on the backward side), with the backward walk calling the companion of the call
        shape it differentiates.

[x] 098 DEPENDENT REDUCTIONS ARE NOT DIFFERENTIABLE (a declared gap, refused loudly).

        CLOSED 2026-10-02 by endeavour 177 (overlay, pending fold): reduce-warp and reduce-workgroup differentiate
        through a (declare (reduction-vjp f)) on the combiner -- f takes (own state, result, result adjoint) and
        returns the own adjoint; checked on the forward pass.  Specs 177/01-09 (BMG), CUDA twins 177/10-13.
        Without the declaration the refusal stays and names the fix (177/errors/05, 176/errors/11).  The
        dependent grid-reduce! moved to BUG 102.

        WHAT.  (reduce-warp | reduce-workgroup | grid-reduce! #'combiner ((var identity ...) ...)) --
        endeavour 176 Phase 3.  Under --differentiate the AD path refuses it:

            reduce-warp: dependent reductions are not differentiable yet (BUG 098) -- the variables
            interact inside the combiner #'ARGMAX-COMBINE, so the backward pass has no rule for them.

        WHY NOT EASY.  The independent form differentiates by splitting into per-clause reductions, each
        with its own VJP -- exact because the clauses do not interact.  A dependent combiner couples its
        variables inside a user function, and a scratch-based cross-thread reduction differentiated
        mechanically is SILENTLY wrong (see the cross-thread-dataflow note), so a loud refusal beats any
        partial answer.

        OPTIONS (decided 2026-10-01 to defer; regroup after Phase 3):
          * a user-registered VJP for the combiner (Chris: not opposed), in the spirit of endeavour 123's
            FFI VJPs -- general, but users write the transpose;
          * special-casing selection combiners (argmax / argmin): the gradient goes to the winning value,
            none to the index -- covers the motivating case only.

        SPECS.  176/15-18 carry SKIP-WITH[--differentiate] naming this bug; 176/errors/11 pins the refusal.


[x] 099 A TOP-LEVEL COPY BINDING, (let ((v0 v)) ...), DROPS v0's ADJOINT -- a SILENTLY wrong gradient.

        FIXED 2026-10-02 (overlay, pending fold): a copy-binding clause at the head of %handle-single-value-backward,
        scoped to scalar dataflow (not a tensor input, scratch tile or view alias; only when v has an adjoint).
        Specs 124/15 (6.0, was 3.0) and 124/16 (6.0, was 0.0).

        MEASURED (endeavour 177 Phase 0, BMG, VERIFY-AUTODIFF, A = 1.0 + 0.1*k):

            (let ((v (~ A row col)))
              (let ((v0 v))
                (set! (~ C row col) (* v v0))))        ; d/dA = 2A = 2.4 at A[0,2]

            analytical=1.2   numerical=2.4000244

        The backward computes V0_ADJ and never folds it back into V_ADJ.  No reduction, no loop --
        just a let that names a variable.

        LIKELY CAUSE (a hypothesis; read, not proven).  A flat-ANF binding (V0 V) reaches
        %handle-single-value-backward (src/autodiff.lisp), which has no clause for a bare-symbol
        value and falls through to its final (t nil).  The copy rule DOES exist -- in
        %backward-value-expr ("copy: v <- s => s_adj += v_adj"), used for let/if VALUE expressions --
        but the top-level walk never goes there.

        PROBE.  put_temp_files_here/177/zz-probe177-a-alias.crisp

[x] 100 IN-PLACE SCALAR WRITES ARE INVISIBLE TO AD -- set! of a local, and the in-place reductions,
        both give SILENTLY wrong gradients.

        FIXED 2026-10-02 (overlay, pending fold), endeavour 177 Phase 1: the AD path VERSIONS top-level in-place
        scalar writes -- (SET! V e) becomes the binding (V%V1 e); a reduce-warp / reduce-workgroup of V becomes
        the copy (V%V1 V) plus the reduction on V%V1 -- and later reads use the new version.  The primal replay
        is split after each copy so the reduction re-runs there (%ad-version-in-place-writes,
        %ad-assemble-primal-replay).  Adjoints need no new rule: the copy rule (099) and the existing VJPs.
        Specs 124/17 (108, was 6.0), 124/18 (8.0, was 1.0), 175/65 (896, was 56), 175/66 (56, was 29.2),
        175/67 (33996.8, was 531.2).  STILL OPEN, by design: writes inside if/loop bodies, a variable rebound
        later or used in a later multi-value binding (not versioned), and grid reductions (not replayed).

        MEASURED (endeavour 177 Phase 0, BMG, VERIFY-AUTODIFF, A = 1.0 + 0.1*k):

        (a) set! of a scalar local --
                (set! v (* v v))  (set! (~ C row col) (* v v))       ; C = A^4, d/dA = 4A^3
                analytical=2.4   numerical=8.109375 (central FD at h=0.5; exact 6.912)
            2.4 = 2A: the backward differentiated the LAST line against the ORIGINAL v and dropped the
            set! entirely.  The dumped _GRAD has no adjoint flow through the assignment
            (%gfw-process-set! handles only a (~ ...) place) and its primal replay binds v to the
            pre-set! value.

        (b) a reduction followed by a NONLINEAR use of the reduced variable --
                (reduce-warp #'+ v 0.0)  (set! (~ C row col) (* v v))  ; per warp sum(C) = 16 S^2
                analytical=56.0   numerical=896.0
            The reduction's own VJP (175) is right.  What is wrong is the PRIMAL the backward uses for
            v afterwards: the replay is a LET of the forward's bindings only, so it never runs the
            reduction, and every later use of v sees the pre-reduction value (2*v*g where it should
            be 2*S*g).  175's specs never caught it because every one of them uses the reduced value
            LINEARLY (C = v), where the primal does not enter the adjoint.

        (c) both together, the snapshot shape 177's design proposed --
                (let ((v0 v)) (reduce-warp #'+ v 0.0) (set! (~ C row col) (* v v0)))
                analytical=28.0   numerical=56.0          (BUG 099 and 100b at once)

        SCOPE.  None of the 126 specs carrying VERIFY-AUTODIFF mutates a scalar with set!, so (a) has
        never been gradient-checked.  Loops (107) have their own iteration-local handling and were not
        probed here.  Every in-place reduction form (reduce-warp, reduce-workgroup, grid-reduce-*,
        and 176's independent split, which lowers to them) shares (b) -- only reduce-warp measured.

        LIKELY SHARED FIX (hypothesis).  Version in-place scalar writes on the AD path -- each set! /
        reduction of x binds a fresh name the later code reads -- so the replay can run them in
        order and each version carries its own adjoint.  149's statement replay is demand-driven for
        scratch TILES only (%ad-replay-forms-for-scope); it does not reach scalars.

        PROBES.  put_temp_files_here/177/zz-probe177-{b-post,c-snap,d-set}.crisp

[x] 101 PADDING LANES OF AN active-threads REDUCTION RECEIVE THE FULL GRADIENT -- silently wrong.

        FIXED 2026-10-02 (overlay, pending fold): %175-vjp-reduce-warp keeps the ungated sum, then zeroes the
        adjoint of lanes at or past active-threads.  Specs 175/63 (0.0, was 16.0), 175/64 (active lane, 16.0),
        176/19 (independent split, 0.0, was 48.0).

        MEASURED (endeavour 177 Phase 0, BMG, VERIFY-AUTODIFF): (reduce-warp #'+ v 0.0 8), every lane
        writes v, so per warp sum(C) = 16 * (sum of lanes 0..7).

            at.A=0,2  (active lane)    analytical=16.0  numerical=16.0     PASS
            at.A=0,10 (padding lane)   analytical=16.0  numerical=0.0      FAIL

        CAUSE (read in %175-vjp-reduce-warp).  The VJP is `(reduce-warp #'+ v_adj 0.0)` WITHOUT
        active-threads, justified by "the inactive lanes' adjoints are zero".  That is true of
        nothing here: padding lanes HOLD the result (175/04 pins that), so their OUTPUT adjoints are
        real and belong in the sum -- correct.  But the all-reduce then hands the sum back to EVERY
        lane as its INPUT adjoint, and a padding lane's input never entered the reduction; it must get
        zero.  Fix shape: keep the full sum, then (if (< lane n) sum 0.0).  reduce-workgroup's VJP
        very likely shares it (unmeasured).

        PROBES.  put_temp_files_here/177/zz-probe177-e-act{2,10}.crisp

[ ] 102 A DEPENDENT grid-reduce! IS NOT DIFFERENTIABLE (a declared gap, refused loudly).

        WHAT.  Endeavour 177 made the dependent reduce-warp and reduce-workgroup differentiable through the
        combiner's (declare (reduction-vjp f)).  The grid-level form is still refused under --differentiate,
        even with the declaration:

            grid-reduce!: a dependent reduction is not differentiable yet at this level (BUG 102) -- reduce-warp
            and reduce-workgroup are, through the combiner's reduction-vjp.

        THE LOWERING IS KNOWN, and simpler than the all-reduces: no replay and no sum.  The result is read
        from the return cells (a backward kernel's &out buffers hold the forward's outputs -- the
        VERIFY-AUTODIFF harness restores them deliberately), the result adjoint is the cells' _GRAD, and
        each thread calls the local VJP on (own state, result, result adjoint).  The own state is the
        variable itself: a grid reduction is not versioned or replayed, so the backward holds its
        pre-reduction value.

        THE BLOCKER IS MEASUREMENT.  A dependent grid-reduce! needs a return cell per clause, so an argmax has
        two &out cells, and VERIFY-AUTODIFF allocates, seeds and reads exactly ONE output.  Shipping an
        unmeasured gradient is how BUGs 099-101 got out, so this stays refused until the harness can take
        extra &out cells (loss on the first; the others zero-seeded, their forward values restored).

        SPECS.  177/errors/02 pins the refusal.  (176/15-18 carried SKIP-WITH[--differentiate] for BUG 098 --
        a FALSE gap claim, removed 2026-10-02: those kernels have no differentiable input, so their backward is
        empty and never reaches the reduction; they pass under --differentiate as they are.)

[x] 103 A SCALAR set! INSIDE A LOOP HAD NO BACKWARD -- silently zero gradient.

        FIXED 2026-10-03, endeavour 178 (overlay, pending fold): %gfw-process-set! (src/autodiff.lisp) gains
        the rule for (set! V x) of a scalar local: x_adj += V_adj, then V_adj := 0.

        MEASURED (BMG, VERIFY-AUTODIFF) before the fix, every one analytical=0.0 numerical=1.0:

            (let ((p 0.0)) (dotimes (i 8) (set! p (+ p (~ A i)))) (set! (~ out) p))      at.A=5
            the same with loop-vector-stride, single thread
            (let ((p 0.0)) (loop-vector-stride A (i) (set! p (+ p (~ A i)))) (grid-reduce! #'+ p 0.0 out))
              -- which is reduce-vec's whole expansion, at 1, 2 and 3 elements per thread
            The SAME update outside a loop:  analytical=1.0  PASS.

        CAUSE.  BUG 100 versions top-level in-place scalar writes into fresh bindings, so a straight-line
        set! never reaches the backward as a set!.  A LOOP-CARRIED variable cannot be versioned, so its set!
        does reach %gfw-process-set!, which handled only (set! (~ t i..) v) and returned NIL for
        (set! v x).  The emitted backward loop body had t3 = p + t2's adjoint rule but nothing feeding
        t3_adj, which is reset to zero each iteration (107's iteration-local reset).  No spec caught it:
        no VERIFY-AUTODIFF spec had a loop-carried scalar (145/01 has one but only compiles).

        THE LIMIT is BUG 105.  SPECS.  178/14 (sum), 178/15 (difference, -1), 178/10-12 (reduce-vec, all
        strategies, 300 elements over 128 threads).  178/reduce-vec.unit.lisp pins the taint analysis.

[x] 104 A STRING REACHING ANF WAS "Unsupported form for anf-transform".

        FIXED 2026-10-03, endeavour 178 (overlay, pending fold): anf-is-atomic? (src/anf-transform.lisp)
        accepts a string -- a constant, like a number.

        MEASURED: (let ((p 0.0)) (loop-vector-stride ..) (grid-reduce! #'+ p 0.0 out :strategy :atomic
        :message "a sum")) died under --differentiate:  Unsupported form for anf-transform: "a sum".  At top
        level the same grid-reduce! compiled; inside a LET its :message reaches ANF as an argument.  Every
        reduce-vec is a LET, so reduce-vec :message hit it.  SPEC.  178/03 (:message, --differentiate pass).

[ ] 105 A NONLINEAR LOOP-CARRIED VARIABLE IS NOT DIFFERENTIABLE (a declared gap, refused loudly).

        WHAT.  The backward replays a loop in FORWARD order and never re-runs the loop's set!s, so inside the
        backward loop a variable set! across iterations holds a STALE primal.  BUG 103's rule is exact when
        the body's derivatives never read that primal -- a running sum or difference.  A running product,
        min or max does read it, and before 178 gave a silent zero (BUG 103); after BUG 103's rule alone it
        would give a different wrong number.  So %gfw-process-dotimes now calls %ad-check-loop-carried-primals:
        it taints every variable the loop body set!s that is bound outside the loop, closes over the body's
        bindings, and refuses if any emitted backward form reads a tainted primal outside a replayed LET
        binding:

            Cannot differentiate this loop: p is updated by set! across iterations (loop (i 8)), and the
            gradient of the loop body depends on its value at each iteration. ...

        THE FIX is the 172/175 prerequisite never done: a REVERSE-order backward loop with the per-iteration
        primal available (a tape, or recompute-from-start per iteration).  Until then reductions keep their
        semantic VJPs (which is why grid-reduce! differentiates + only, and reduce-vec with it).

        SPEC.  178/errors/09 pins the refusal.

[/] 106 VERIFY-AUTODIFF ON CUDA CANNOT ALLOCATE :global IMPLICIT SCRATCH -- and the refusal CRASHED the runner.
        PARTIAL 2026-10-13 (housekeeping review): the runner CRASH is fixed (below); the gap -- :global implicit scratch on the CUDA VERIFY-AUTODIFF path -- remains.

        MEASURED, A100 pod, 2026-10-03 (branch reduce-vec).  178/13 (reduce-vec, default :last-man-standing,
        VERIFY-AUTODIFF[CUDA]) reached %vad-global-scratch-unsupported (tests/verify-autodiff-runner.lisp).  The
        refusal itself is honest -- the :global scratch path (BUG 084) was written for :l0 only -- but its
        FORMAT string used ~<newline> continuations in a CRLF file (see memory: tilde-continuation-breaks-on-CRLF),
        so PRINTING it raised a FORMAT error, which escaped the per-spec handler and killed the whole
        --differentiate phase (1364 specs in, no summary; run-on-pod.sh logged it as CRASH).

        FIXED (the crash): both ~-continued messages in verify-autodiff-runner.lisp (lines 759, 2285) joined
        onto one line.  178/13 moved to :strategy :atomic (local scratch only, which CUDA allocates -- 175/14).

        OPEN (the gap): no GRID-level reduction (last-man, cas, second-stage) is gradient-checked on NVIDIA;
        175-177 have no such [CUDA] spec, almost certainly for this reason.  The fix is the CUDA twin of the
        L0 :global path -- cuMemAlloc plus the same descriptor words, zeroed per launch (BUG 084's re-zero
        rule) -- then a [CUDA] copy of 178/10 (default strategy) and 178/12 (:cas).

[x] 107 SPIR-V KERNEL-ARG METADATA NUMBERED FROM A FIXED !100 -- duplicate ids once a module passes !99.

        MEASURED 2026-10-07 (endeavour 180).  inject-spir-kernel-metadata (src/compiler.lisp) appends the
        OpenCL kernel_arg_* metadata to the printed IR TEXT, numbering it from a hard-coded 100.  A module
        that already defines !100 or above gets a second definition, and llvm-as refuses the .temp.ll:
            error: Metadata id is already used
            !101 = !{!"none", !"none", ...}
        Two ways to get there:
          * crisp-compile --debug --ir-target=spv on any non-trivial kernel (debug info numbers past 100) --
            the side finding of 180's probe 2, e.g. benchmarks/reduction/step5_reduce_vec/sum.crisp.
          * since 180, without --debug: one !llvm.loop ID per annotated loop.  A 110-loop kernel
            (put_temp_files_here/e180/many.crisp) reproduced it before the fix.

        FIXED (overlay, 2026-10-07): the base is (max 100 (1+ highest id already in the text))
        -- %max-metadata-id.

[ ] 108 A LET SILENTLY DROPS A DECLARATION IT DOES NOT KNOW.
        RE-VERIFIED 2026-10-13 (housekeeping review): still silent -- (declare (gird-level)) in a let compiles with rc=0.

        MEASURED 2026-10-07 (found during endeavour 180).  analyze-let-expression strips every leading
        (declare ...) and %check-context-declarations looks only for grid-level and workgroup-level.  Any
        other spec is ignored without a word, so a typo is invisible:
            (let ((acc 1.0))
              (declare (gird-level))       ; compiles -- and the let is NOT grid-level
              ...)
        put_temp_files_here/e180/typo.crisp compiles to SPIR-V with rc=0.

        180 closed this for UNROLL only (refused with "allowed only at the start of a loop body").

        LIKELY FIX (a hypothesis): refuse any spec a let does not understand, naming it.  First list what
        let bodies legitimately carry today -- expansions write (declare (grid-level)) / (workgroup-level),
        and the design doc says `use` may appear in a let -- so the allow-list does not break a lowering.

[/] 109 BMG DROPS A VALUE DEFINED IN A DIVERGENT IF AND THEN CARRIED THROUGH A LOOP -- correct IR, wrong answer.

        MEASURED 2026-10-08 (found during endeavour 181; worked around there, NOT fixed).  The first cut of
        last-man's strided sweep seeded each thread's accumulator and then folded more partials in a loop:
            (let ((val (if (< lid ng) (~ gv lid) identity)))     ; the SEED
              (dotimes+ (k extra) ... (when (< p ng) (set! val (fn val (~ gv p))))))
              (reduce-workgroup fn val identity ...))
        On BMG (B580, driver 32.0.101.8864) the seed was LOST -- val came out as the loop's folds alone --
        in some kernels and not others:
            181/01 single grid-reduce!      PASS  -> FAIL once allocas were moved to the entry block
            181/03 independent (+ , max u64) FAIL (outs = 260096 - 15872: exactly the 32 seeds missing)
            181/05,/06 reduce-vec          FAIL (out 0 -- its only non-zero partial is a seed)
            probes: one clause, two float clauses, float + u64 sum -- all PASS
        Deterministic for a given compiled kernel; which kernels fail moves with unrelated code shape.

        THE IR IS CORRECT.  Checked by hand at -O3 (put_temp_files_here/e181/r03.opt.ll, crisp-compile
        --debug keeps it): the seed's load feeds a phi that enters the loop, the loop's fadd chain starts
        from it, and the post-loop shuffles read the loop's result.  Not the hoist either: the launcher's
        partials buffer is sized and bound correctly, and disabling its zero-fill changed nothing.  Only
        SEEDS were ever lost; the loop's own folds were never wrong in any run.  Same signature as BUG 030:
        correct LLVM IR, correct-looking SPIR-V shape, IGC computes something else.

        TRIED: every alloca in the ENTRY block (one overlay on llvm-build-alloca -- standard frontend
        practice, and mem2reg can then promote them).  It moved the failure (05/06 fixed, 01/02 broken), so
        mid-function allocas are not the cause on their own.  Reverted; worth remembering for BUG 030.

        WORKAROUND (181, in the lowering): no seed.  Each accumulator starts at the IDENTITY and the loop runs
        from k = 0, so the first partial is folded like every other.  All 10 181 specs and the 175-178
        last-man specs pass on BMG.  Cost: one identity-fold per thread in one workgroup per launch.

        OPEN: a minimal reproducer for Intel (bug.ll + loader, like igc-bug-report/ for 030) -- not built.
        Until then, the rule for lowerings: on SPIR-V, do not carry a value out of a divergent IF into a
        loop when a branch-free shape is available.

[x] 110 FORMAT ~<newline> CONTINUATIONS IN CRLF FILES -- every one is a crash on its error path.

        MEASURED 2026-10-08 (found during endeavour 181).  In a CRLF source file a FORMAT string's
        "~<newline>" continuation is really "~<return><newline>", and FORMAT reads "~<return>" as an
        unknown directive: "error in FORMAT: Unknown format directive (character: Return)".  So the
        message that was supposed to explain a problem crashes instead.  Seen live in 181/02 before the
        fix: the hoister's ":match-num-workgroups is not implemented yet" refusal died this way.
        (The same trap bit 178/13 -- see memory note tilde-continuation-breaks-on-crlf.)

        COUNT, 2026-10-08 (bytes "~\r\n" in CRLF files under src/):  autodiff.lisp 7, compiler.lisp 3,
        package.lisp 14, analysis/core.lisp 2, hoist-cuda/main.lisp 13, hoist-l0/main.lisp 12 = 51.
        Some may sit in docstrings or comments, where they are harmless; the FORMAT-string ones are not.
        181 fixed the two it touched (the :match-num-workgroups refusals in both hoists).

        LIKELY FIX (a hypothesis): rewrite each FORMAT-string continuation as one long line or ~%
        joins (what the overlays already do, since they are LF), and add a unit test that scans src/
        for "~\r\n" inside string literals.  Mechanical, but touches ~50 messages: its own small sweep.

        FIXED 2026-10-08.  Of the 51 tilde-CR-LF byte sequences, 27 were in comments (harmless) and 24 in
        string literals -- all in (error "...") calls, nine messages: autodiff.lisp (6), hoist-cuda/main.lisp
        (10), hoist-l0/main.lisp (8).  Each continuation was JOINED exactly as FORMAT would have read it
        (tilde, CR, LF and the next line's indentation removed), so the printed messages are unchanged.
        Guard: tests/test-source-hygiene.lisp (run-ci) scans src/ for a tilde + CR LF inside any string
        literal; proven by planting one (red) and removing it (green).

[ ] 111 THE CAS RETRY LOOP READS ITS LOCATION WITH A PLAIN, NON-ATOMIC LOAD -- a data race in LLVM's model.

        FOUND 2026-10-10 (endeavour 184).  %atomic-binop-expand / %atomic-op-expand (src/analysis/ops.lisp)
        read the location with (~ loc) -- an ordinary load -- while other threads cmpxchg it.  LLVM's memory
        model makes a non-atomic load that races with a write return undef, so the expansion is undefined
        behaviour on paper.  In practice it is harmless today: the GPUs return a real value, and LLVM cannot
        move the load across the cmpxchg on the same address.  Nothing observed; no spec fails.

        LIKELY FIX (a hypothesis): make that read a relaxed (monotonic) atomic load at device scope -- the
        same ordering and scope every Crisp atomic uses since 184 step 2.  Needs an atomic-load form, or an
        :atomic flag on the aref's load.  Small and independent of 112.

[ ] 112 A FAILED CAS ATTEMPT RE-READS MEMORY INSTEAD OF USING THE VALUE cmpxchg RETURNED. (enhancement)

        MEASURED 2026-10-11 (endeavour 184).  Each retry is: load old; new = f(old, arg); cmpxchg; on failure
        LOAD AGAIN.  The cmpxchg already returned the value that beat it, so the second load is one wasted
        round trip per FAILED attempt.  Only warp-level CAS fails often: after 184, rollup warp_cas is 3.7 ms
        on H100 PCIe and 3.9 ms on BMG, and the bound on this fix is about 2x there.  wg_cas would not move.
        Most of warp_cas's cost is contention (hundreds of warp leaders on ONE word), which is the strategy,
        not the lowering -- so this is deliberately deferred.

        THE DESIGN QUESTION: the loop needs BOTH the old value and the success flag from ONE cmpxchg, and the
        semantic-atomic-cas node yields one (result-mode :old or :success).  Success must compare BIT
        PATTERNS, not numbers (+0.0/-0.0, NaN) -- the reason %atomic-cas-ok! exists.  Options: a node yielding
        both (Crisp multiple values), or carry the returned bits and compare them as an integer.

[ ] 113 SMALL UNEXPLAINED MATMUL SLOWDOWNS AFTER 184 STEP 3 (allocas in the entry block).

        MEASURED 2026-10-11.  Step 3 removed all stack traffic from these kernels yet they got slightly slower:
          H100 PCIe (main vs cas-lowering, iters 20):  chap2_tiling 0.97x / 0.98x,  chap3_async 0.98x / 0.98x
          BMG Docker (A/B of the step-3 block, iters 5):  sec2_top_fp16 Crisp_V_wg256xe -3.1% / -3.4%
        Register pressure is REFUTED for chap2/3: ptxas -v gives 254 -> 250 and 254 -> 254 registers, and no
        stack either way.  Everything else step 3 touched got faster (chap1_handrolled_mma 1.5-1.7x on H100;
        BMG sec2_top fp32 +26%, sec3 tuned +13-17%).  Data: put_temp_files_here/184/findings.md.

        NEXT: re-measure with more iterations before believing it; if it holds, diff the SASS / IGC asm.

[x] 114 FIXED (238, 2027-01-01) -- c-t-assert INSIDE A FUNCTION BODY NEVER CHECKS ANYTHING -- (c-t-assert (equal 1 2) "x") compiles.

        FOUND 2026-10-12 (adversarial sweep).  c-t-assert expands to (eval-when (...) (unless cond (error ..))).
        At TOP LEVEL that eval-when runs, so the assert works.  Inside a def-function body the analyzer's
        analyze-eval-when (src/analysis/control.lisp) turns the form into a void literal and never evaluates it.
        Chapter 41 marks c-t-assert as implemented and says a false test "errors and ceases compilation".
        Consequence: every in-function c-t-assert in the spine is VACUOUS -- 009/05, 010/11, 015/cell-02-props,
        064/tensor-02-props, 066/02 and 066/06 -- and 008/errors/c-t-assert-fail passes only because its
        CHECK-FAIL was set to an unrelated type-mismatch message.
        WHY NOT FIXED: making it loud needs a decision on what "compile-time evaluable" means in a body.  Those
        specs ask about variables' TYPES -- (element-type~ c), (address-space~ v), (exec-mode~ config) -- which
        only analysis knows; a macro-expansion-time EVAL cannot see them, and a naive fix turns ~6 specs red.
        Adversarial spec: tests/adversarial/compile-time/adv-022-ct-assert-in-body.crisp (KNOWN-ISSUE ADV-022).
        CAUSE (confirmed): as above -- and Lisp EVAL was the evaluator at top level too, so it could see neither a
        variable's type nor Crisp's accessors, nor run (sizeof T) (c-t-output printed "not known" for all of them).
        FIX (endeavour 238): c-t-assert / c-t-output run on ct-eval, a restricted interpreter over Crisp forms
        (src/analysis/compile-time.lisp).  In a body it runs in the analyzer with the body's environment
        (analyze-c-t-form), so (type-of x), (element-type~ v), (address-space~ v), (sizeof T) and a template's
        bound T are known.  The "decision on what compile-time evaluable means in a body" is the vocabulary in
        chapter 41, *What the compiler can evaluate*.  The six vacuous spine asserts are real now: three were fixed
        to Crisp's = (they used Lisp's equal / eq), and 008/test-enums named an enumeration (access) Crisp no longer
        has.
        VERIFIED: tests/spec/238-c-t-evaluations/errors/02-false-in-a-body (was adv-022, graduated); every one of
        238's 95 positive assertions fails the compile when flipped; 008/errors/c-t-assert-fail has its true
        CHECK-FAIL.

[ ] 115 022-def-kernel/errors/06 AND 08 ("voidp is not a legal return type") PASS FOR AN UNRELATED REASON.

        FOUND 2026-10-12.  Both define (def-function () ...) -- a function with NO NAME -- and have no
        CHECK-FAIL, so any error passes them.  Whether a def-function may return voidp is therefore untested;
        base-ptr~ already returns voidp.  022/errors/04 (voidp PARAMETER illegal) is a commented-out TODO and
        its premise was overtaken by endeavour 122 (see 122-ffi/08).  Decide the return rule, then give 06/08
        a name and a CHECK-FAIL (or delete them).

[ ] 116 011-incomplete-types/01-incomplete-declarations IS VACUOUS: its functions are never instantiated.

        FOUND 2026-10-12.  five-shirts / five-pants take incomplete types, so they become implicit templates;
        nothing calls them, so nothing is analyzed or emitted (the module holds only accessors).  The spec says
        "each of these five type declarations should compile correctly" and proves nothing about it.  Writing
        the equivalent with a COMPLETE type exposed ADV-018 (accessors on c-t-qualified structs did not work at
        all).  Give the spec a kernel that calls each function.

[ ] 117 AD REFUSES A c-t-QUALIFIED STRUCT PARAMETER: "Function USE-CFG is not differentiable."

        FOUND 2026-10-12, right after ADV-018 made such values usable at all.  A sub-function taking
        (my-cfg :exec :fast) -- or a def-type alias of it, fast-cfg -- is refused under --differentiate,
        while the same function over a plain (no c-t member) struct differentiates fine.  The AD walk runs on
        raw forms; %crisp-struct-type-p (src/autodiff.lisp) takes the head of a list but not an alias symbol,
        and the shadow-struct naming (%shadow-type-name-for -> NAME_ADJ) would need the struct NAME, not the
        alias.  Loud, not silent.  Not a regression: before ADV-018 these values did not compile forward.
        Spec: tests/spec/018-def-type/08-def-type-ct-struct-alias.crisp carries a SKIP-WITH[--differentiate].

[ ] 118 (local-size :set-to (warp-size)) IS NOT RESOLVED WHEN PINNING THE SPIR-V SUBGROUP SIZE.

        FOUND 2026-10-12 while rewriting the "Sum a Vector using Warps and Shuffles" doc example.  A kernel
        with a warp collective, compiled --ir-target=spv --hardware-profile=bmg, is refused ("its SPIR-V
        subgroup size cannot be pinned ... needs ... a compile-time (local-size :set-to N)") when N is
        (warp-size); the literal 16 compiles.  The chapter used to claim the declaration "follows it
        automatically".  Loud, not silent.  The chapter now uses a literal and cites this bug.

[x] 119 sqrt AND rsqrt ARE DOCUMENTED (chapter 32/02, marked implemented) BUT ARE "Unsupported form".
        FIXED 2026-10-12 (endeavour 185): sqrt rsqrt abs clamp *! tanh erf exp2 + ash logand logior logxor lognot popcount, with AD; integer division per chapter 32/06.

        FOUND 2026-10-12 while verifying the agent guide.  Checked on spv and ptx:
          work:     exp log log2 sin cos tan asin acos atan pow atan2 max min  (PTX transcendentals need libdevice)
          missing:  sqrt rsqrt (documented)  ...  tanh abs/fabs floor ceil trunc fmin fmax exp2 log10 sinh cosh erf
                    (not documented, but layernorm / softmax / GELU-style contest kernels reach for them at once)
        op-rsqrt-approx exists.  Most map straight onto LLVM intrinsics (llvm.sqrt / fabs / floor / ceil / trunc /
        minnum / maxnum) on both backends; each also needs an AD rule.  Chapter 32/02 now marks sqrt / rsqrt 📝.

[/] 120 FIXED BY THE DRIVER (234 follow-up, 2026-12-31; overlay, pending fold) -- BMG: FOUR INLINE INTEGER floor / round DIVISIONS IN ONE KERNEL RUN AND STORE NOTHING.
        FIX 2026-12-31: the workaround is lifted on SPIR-V.  %185-helper-call is noinline on NO backend now, and
        %185-divmod-helper (at first noinline on PTX only; see below) neither (src/codegen.lisp, via the overlay).  Evidence, Arc B580 on Intel
        driver 32.0.101.9261 (dated 2026-11-26): with a twin compiler that inlines both helpers (0 calls in the
        ocloc ISA), all three failure modes pass on metal: 05c floor/round, 17c popcount lane 0, and 16-ash
        zeModuleCreate.  The 185 specs + probes run 34/35, the same as the shipped compiler; the one failure is
        05g-probe-intvec, whose EXPECTATION was wrong (now corrected to 13 18 -13 23).  20 more metal dirs
        (046 138 139 142 145 146 149 173 175-177 181 200 211 212 225 226 228 230 234) pass, except that the two
        noinline validators fail as designed; they are now validate-spv-{200,211}-helpers-inlinable.
        WHY IT MATTERED: on SPIR-V every shift / popcount / integer floor division was an IGC stack call.  The 234
        workgroup radix sort ran 20-39% slower for it (put_temp_files_here/234/ablate/FINDINGS.md).
        CAUSE OF THE ORIGINAL FAILURE: still unknown -- the old driver cannot be re-tested, and Crisp has changed
        since 2026-10.  A driver older than 32.0.101.9261 may still hit it (INSTALL.md / writing-crisp.md say so).
        PTX divmod noinline: LIFTED too (same day, H100): the 185 integer-division specs pass inlined and a floor /
        round micro-benchmark ran 887 -> 713 us.  %185-divmod-helper is inlinable on every backend (234 sort.md C12).
        ORIGINAL REPORT:

        FOUND 2026-10-12 (endeavour 185 P0).  Kernel with four (let ((q r (round (+ z 5) (+ z 2)))) ...) stores
        inline: Level Zero reports success, the output buffers keep their initial contents.  The pre-opt IR is
        correct, the SPIR-V is correct (all 8 OpStores present, unconditional).  The failing kernels are the only
        ones -O3 SLP-vectorized: <4 x i32> SDiv/SRem plus <4 x i1> INotEqual / LogicalAnd / Select.  The same
        division through a function call is correct; inline truncating / and rem (left scalar) are correct.
        Rewriting the corrections as shift/mask integer arithmetic did not help (InstCombine re-forms the
        selects).  An attempt to switch SLP off for SPIR-V did not take effect (*target-backend* is probably not
        :spirv when opt runs) -- inconclusive.
        WORKAROUND (agreed): integer floor / ceil / round lower to a call to an internal noinline helper
        (__crisp_idiv_<mode>_<type>[_qr]).  STILL OPEN: is this an IGC bug with SLP-vectorized integer / i1
        vectors in general?  If so it reaches beyond 185.  Probes: put_temp_files_here/185/probes/ (05c fails,
        05b / 05d / 05e pass).
        UPDATE (P2, same day): it is NOT vectorization.  With SLP + loop vectorization forced off (no vectors in
        the SPIR-V at all) inline popcount still returned a wrong lane 0 (16 for popcount 0) and inline ash
        still made zeModuleCreate fail (0x70000004, module build failure).  All three -- divmod, popcount,
        ash -- are right once moved behind an internal noinline helper (%185-helper-call).  So the common
        factor is integer code INLINE IN A KERNEL BODY on SPIR-V / BMG.  Suspects: IGC, or something about how
        Crisp emits kernel bodies (the entry wrapper calls the body function; attributes; the BUG 030 volatile
        workaround?).  Probes 17b (passes) / 17c (fails) differ only in an extra store of z.

[ ] 121 A SCALAR bfloat16 LITERAL CRASHES THE COMPILER ON SPIR-V; to-bfloat16 DOES NOT EXIST.
        PARTLY FIXED 2026-10-18 (endeavour 186, see BUG 059): to-bfloat16 / as-bfloat16 now exist and
        (to-bfloat16 x) stores correct RNE bits on BMG.  The scalar 1.0bf LITERAL on SPIR-V is NOT addressed.

        FOUND 2026-10-12 while verifying docs/writing-crisp.md.
          (def-function f () (declare #'(=> bfloat16)) 1.0bf)   --ir-target=spv -> crisp-compile.exe dies with
          "Illegal instruction" (exit 132).  The same file compiles to LLVM IR and to PTX.
          (to-bfloat16 1.0) -> "Unsupported form 'TO-BFLOAT16'" on every target, though the AD code names
          TO-BFLOAT16 as a widening conversion (%ad-widening-conversion-form-p).
        bfloat16 inside the MMA paths is unaffected (the 159 specs); this is the scalar path.

[x] 122 WITH --log-level ABOVE off, crisp-compile.exe WRITES EVERY LOG LINE TO STDOUT AS WELL AS STDERR.
        FIXED 2026-10-16.  CAUSE (measured, not the image-appender guess below): log4cl's
        `(log:config :sane :stream S level)` installs TWO root appenders -- :SANE's CONSOLE-APPENDER, which
        writes to the dynamic value of *TERMINAL-IO*, and a TRICKY-CONSOLE-APPENDER on S.  A temporary
        exit-hook dump inside the exe showed both receiving all 421 messages.  In the executable
        *TERMINAL-IO* is the process's stdout; under `sbcl --script` it is not, which is why every
        in-process probe came back clean.  FIX: %drop-terminal-io-log-appender (src/compiler.lisp), called
        by initialize-compiler after :sane, removes the plain console appender.  001/01 at --log-level=info:
        stdout 0 log lines (was 303), stderr 303; debug: stdout 0, stderr 1217; off: unchanged.
        (log4cl:clear-logging-configuration was tried first, on the wrong theory, and changed nothing.)
        Found 2026-10-15 (refactor-oct) while moving main.lisp's progress chatter to log:info.  Pre-existing:
        the leaked lines are ALL the compiler's log output, not just the moved ones.

        MEASURED.  crisp-compile.exe --log-level=info 170/02-fma-double: stderr holds 631 <INFO> lines, and
        `2>/dev/null` still leaves 632 log lines on stdout -- interleaved with the IR the user may be piping.
        At the default (off) nothing leaks, which is why nobody noticed.

        NOT reproducible in a plain SBCL process.  After ql:quickload :crisp + initialize-compiler :info,
        log4cl:all-appenders is three CONSOLE-APPENDERs with no stream plus the TRICKY-CONSOLE-APPENDER on
        stderr that `(log:config :sane :stream *error-output* level)` adds -- yet a probe log:info lands on
        stdout ZERO times (put_temp_files_here/refactor/appenders2.lisp, also with :clear first and with the
        config applied twice).  So it is specific to the saved executable: likely a console appender kept
        in the image whose stream resolves to the process's stdout at run time.

        NEXT: inspect log4cl:all-appenders from inside the exe (e.g. a temporary --dump-appenders flag), and
        try removing every appender (log4cl:remove-all-appenders on root and children) before the :sane call.

[ ] 123 THE IN-PROCESS E2E RUNNER INTERMITTENTLY SEGFAULTS LATE IN A FULL RUN (exit 139, no Lisp backtrace).
        Seen 2026-10-16, refactor-oct: 2 of 8 full `sbcl --script tests/run-specs.lisp` runs that day died
        at 83% and 92% of the run (3319 / 3651 of 3987 spec lines), at DIFFERENT specs -- one during an L0
        on-metal hoist run (175/19), one during a plain compile (08-diff-reduce-workgroup-argmax-loser).
        Both specs pass alone, and the next full run passed.  Compiler code was IDENTICAL between a clean
        run and the first crash (only matmul.py / the fixture / hoisters had changed), so not a code
        regression.  Nothing in the Windows Application log (no GPU reset, no WER crash record).
        HYPOTHESIS: memory growth over a long in-process run (BUG 027's LLVM-object leak) or a foreign-code
        fault in the in-process L0/CUDA bindings.  NEXT: log the process's working set every N specs, and
        run with a larger --dynamic-space-size to see whether the crash point moves.

[ ] 124 (occupancy-target N) CAN SILENTLY FORCE REGISTER SPILLS -- and Crisp cannot see it coming.
        OPTION (b) DONE 2026-10-18 (endeavour 186), NOT YET RUN ON A GPU: the CUDA hoister's launcher
        (emit-kernel-resource-report, src/hoist-cuda/main.lisp) and both bench harnesses
        (benchmarks/{matmul,reduction}/crisp/bench_harness.cu) query cuFuncGetAttribute NUM_REGS +
        LOCAL_SIZE_BYTES after cuModuleGetFunction -- ptxas's numbers, as the driver reports them on the
        GPU in use, so no ptxas is needed on the build box.  The launcher prints "Kernel resources:
        registers=N local_bytes=M" and a WARNING when M > 0; the harnesses add "num_regs" / "local_bytes"
        to their JSON (scripts/crisp_bench does not surface them yet) and warn on stderr.  Option (c), a
        compile-time heuristic, not attempted.  Leave open until a pod run shows the numbers.
        MEASURED 2026-10-16/17, LeetGPU challenge 01 (vector add), H100.  The first AntiGravity submission
        declared (occupancy-target 2048) on a loop-vector-stride kernel with (unroll 4).  That is
        __launch_bounds__(256, 8) -> 2048 threads/SM -> a 32-register cap, but the unrolled loop wants ~56-64
        (LLVM precomputes one 64-bit base pointer per unrolled access per array: 12 for unroll 4 over 3
        arrays).  ptxas spilled: Registers 32, Stack 72 B, 0.16 ms.  Dropping the declaration: 56 regs, 0 B,
        0.12 ms (-25%).  The same source on a Tesla showed 63 regs / 0 B, because Turing cannot host 2048
        threads/SM and ptxas ignored the bound -- so the cost is device-dependent and invisible on one GPU.
        NOT a wrong value in a profile: benchmarks/profiles/h100-sxm.crisp's :stream-occupancy-target 1024
        (endeavour 182, measured) allows 64 registers and would not have spilled this kernel.  The hazard is
        a HAND-declared target above the profile's.
        Crisp cannot know the register count before ptxas runs.  Options: (a) docs/writing-crisp.md says it
        (done 2026-10-17); (b) the CUDA hoister / benchmark harness reports ptxas -v registers + spill bytes
        when it builds, and flags a non-zero stack; (c) a compile-time WARNING when a declared target implies
        <= 32 registers on a kernel with an unrolled stream loop (a heuristic, not a proof).

[x] 125 READ-ONLY LOADS ARE NOT CARRIED THROUGH VIEWS: a make-vector / make-matrix view of a read-only
        kernel input loads with plain ld.global, not ld.global.nc (!invariant.load).
        FIXED 2026-10-18 (endeavour 186; specs 186/03-04 + contest-fixes.unit.lisp).  The read-only set
        is now updated per let binding, scoped to the let body (%readonly-syms-after-binding, codegen.lisp):
        a view (make-vector/-matrix/-tensor/-cell) or plain alias of a read-only name joins it; any other
        binding of such a name shadows it and leaves.  The kernel-entry reassembly (A re-bound to the
        struct built from A_PTR ...) is recognised as the same tensor (%kernel-entry-reassembly-p) -- the
        first cut missed that and dropped EVERY param.  186/03's float4 add now emits only
        ld.global.nc.v4.b32 for its operands.  PERF NOT MEASURED -- the LeetGPU float4 kernel would show it.
        CAVEAT (pre-existing, not changed): "params before &out are read-only" is ASSUMED, not enforced --
        (set! (~ A i) ..) into an input compiles, directly or through a view, while A's other reads are
        marked invariant.  Probe: put_temp_files_here/186/probe-write-*.crisp.
        SEEN 2026-10-17, LeetGPU challenge 01 experiment B: (make-vector A float4 :length n4) over the
        read-only input A gave `ld.global.v4.b32`; the scalar original gave `ld.global.nc.b32`.
        CAUSE: %array-node-readonly-tensor-param-p (src/codegen.lisp) marks a load only when the array node
        is a DIRECT semantic-var-read of a symbol in *kernel-readonly-tensor-syms*; its docstring says
        aliases "degrade gracefully to a plain load".  A let-bound view is such an alias.
        FIX SKETCH: record read-only-ness for a let-bound view whose source is a read-only param (a view
        only re-describes the same bytes), so its reads get !invariant.load too.  Impact is likely a few
        percent on streaming kernels -- worth it, but measure.

[ ] 126 THE BACKWARD PASS STORES A float ADJOINT INTO A STRUCT-TYPED GRAD CELL (cell point -> A_GRAD).
        FOUND 2026-10-18 (endeavour 186) when element stores became type-checked (BUG 059).  Before that it
        compiled silently, which means a WRONG GRADIENT: 4 bytes into an 8-byte point.
          052-differentiate-sub-functions/19-struct-propery-accessors and /21-overloaded-struct-prop-function:
            (def-struct point (x float) (y float)); kernel (A &out C) over (cell point :global);
            (set! (x~ (~ C)) (some-operation (x~ (~ A)) (y~ (~ A))))
          --differentiate -> "set!: storing a float into an element of type point" at the generated
          (set! (~ A_GRAD) A_ADJ), where A_ADJ has type FLOAT.  The adjoint of a cell-of-struct input is
          collapsed to one float instead of a point-shaped adjoint (x_adj, y_adj).
        Both specs carry KNOWN-ISSUE[differentiate]: BUG-126, so the suite expects the failure and will
        report UNEXPECTED-PASS once it is fixed.  CAUSE NOT INVESTIGATED; compare the shadow-struct work
        (NAME_ADJ for structs at the kernel boundary), which handles a struct PARAM but evidently not a
        cell OF a struct read through field accessors.

[x] 127 FIXED -- AN OPERATOR CALL WITH MORE THAN TWO OPERANDS SILENTLY DROPPED THE EXTRA ONES.
        FOUND 2026-10-22 (endeavour 190) by the compile-API PyTorch example on the H100: (* x x w) compiled
        as (* x x) -- every value and gradient wrong, no error.  def-binary-op-analyzer and
        def-comparison-analyzer (src/analysis/ops.lisp) built the node from (second expr) (third expr) and
        ignored the rest; the unary / binary math analyzers (sin ..., pow, atan2) had no arity check
        either.  Confirmed in LLVM IR for float and int, * and + and <.  Nested binary forms -- what every
        spec wrote -- were never affected, which is why nothing caught it.
        FIX (Chris's table, 2026-10-22): the CALL FORM now follows Common Lisp -- + - * / min max FOLD
        LEFT, < <= > >= = CHAIN (each operand evaluated once), (+ x) and (* x) are x; refused with a
        message: (/ x) (no silent reciprocal), (+) / (*), an n-ary != (CL's all-pairwise /=), (max x),
        and any other arity for the unary / binary math operators.  #'+ / #'min passed to a reduction
        are untouched: %175-apply-binop always calls them with exactly two operands.
        SECOND HALF: AD reads SOURCE through anf-transform, not the analyzer's nodes, so the backward
        pass still differentiated (* a b c) as (* a b) -- 190-compile-api/04-nary-product-ad measured
        analytical 3 vs numerical 12.  anf-transform now normalises n-ary calls first (%nary-normalize,
        the same helpers); it rebuilds only what changed -- rebuilding every cons broke later EQ-keyed
        passes ("EXPLICIT-RETURN is undefined").  Now analytical 12 = numerical 12 on the BMG.
        SPECS: 190-compile-api/03-nary-operators-metal (every form, on metal, L0 + CUDA),
        04-nary-product-ad (VERIFY-AUTODIFF), errors/01..06.

[ ] 128 VERIFY-AUTODIFF COMPILES SPIR-V ON A MACHINE WITH NO LEVEL ZERO, AND FAILS INSTEAD OF SKIPPING.
        SEEN 2026-10-22 on an H100 pod (endeavour 190): all 136 --differentiate failures were "VERIFY-
        AUTODIFF: forward compile failed" at llvm-spirv (exit 127, not installed) right after "Level Zero
        loader not available -- :l0 runtime disabled".  Auto-selection is SPIR-V only (memory
        verify-autodiff-runtime-selection); with no L0 runtime it should SKIP (or pick CUDA), not compile
        for a runtime it already knows is absent.  Same family: tests/api/test_crisp_api.py defaults to
        the spv target and fails on a box without the SPIR-V toolchain.

[ ] 129 A PTX .metacrisp TYPES A SCRATCH CELL'S SLOTS (ULONG VOIDP ULONG) -- ITS LAYOUT IS POINTER, BYTE SIZE,
        OFFSET.  Found 2026-10-22 (endeavour 190) by the source-mode launch check on the H100 ("scratch ...
        bytes: API 4, launcher 0": the API sized VOIDP 0 and read nothing back).  Kernels and hoisters are
        right (all pass the pointer first); only the recorded TYPES are out of order.  The compile API now
        types cell / tensor slots BY ROLE (%api-mark-pointer-slots), so it no longer matters to it -- but
        any other reader of :physical-signature is misled.  CAUSE NOT INVESTIGATED.

[ ] 130 SUSPECT -- THE CUDA CLUSTER GRID FIX-UP EMITS `return;` INSIDE `int main()`.  %cuda-cluster-grid-fixup-
        string's :exact / :cluster-reach branch ends with `return;`; the launcher's code is all in int main,
        where that is ill-formed C++.  Noticed reading the generated launchers (endeavour 190); NOT
        compiled -- the specs that take that branch use validate-cuda-cluster-no-pad, which the local nvcc
        check did not cover.  Probably wants `return 1;`.

[ ] 131 --math-precision=fast ALWAYS WARNS "the `preserve` request is not honored", though nobody asked for
        preserve: parse-cli-args warns when precision is fast and denormal handling is :preserve -- and
        :preserve is the DEFAULT.  The compile API warns only on an explicit --denormal-handling=preserve
        (endeavour 190, R3); the CLI still warns every time.

[ ] 132 AD HAS NO RULE FOR min / max.  "Function MAX is not differentiable" -- every spec using min/max
        skips --differentiate or is forward-only.  Noticed 2026-10-22 (endeavour 190, BUG 127's spec 03).
        min/max are piecewise-linear: the adjoint flows to the selected operand (ties: pick one, or split).

[x] 133 FIXED -- A def-record's ARRAY MEMBER WAS ONE SLOT IN THE METACRISP, BUT THE KERNEL TAKES ONE PARAMETER
        PER ELEMENT.  Found 2026-10-22 on the H100 (endeavour 190): 060-array/16-hoist-record-with-array's
        source-mode CUDA launcher segfaulted (exit 11) in both pod runs.  (def-record data-rec (counts
        (array int 4))) compiles to four i32 parameters (PTX and SPIR-V alike), but :physical-signature
        said ((0 (ARRAY INT 4)) ...) and every :range after it was short by 3.  The compile API reported 4
        slots for a 7-parameter kernel; the launcher sized crisp_slot[] from that and indexed it to 6.  The BMG
        never saw it: the spec spells its directive `TEST-HOIST[L0] : ...` (space before the colon) and
        the source-mode pass's matcher (%hoist-runs-launcher-p) wanted `]:` -- 17 launcher-running specs
        (records, structs, scratch tensors, cells) were silently left out of the L0 pass.  The matcher
        now allows the space.  Pre-190 nothing read the signature for this (file-mode launchers derive their own
        arguments), which is why it never showed.
        CAUSE: %enumerate-physical-types (src/metadata-val.lisp) returned an array member as one entry.
        FIX: it splits (ARRAY ELEM N) into N x ELEM's own flattening (nested records and arrays of records
        too); :range comes from get-physical-width, which counts the same list.  A BARE (array int 4)
        kernel parameter had the same defect (four u32 in the PTX, one slot in the metacrisp):
        get-physical-width / generate-physical-signature now split it too, and the API and the
        source-mode hoister give it roles FIELD 0..N-1, as for a record.  def-structs unchanged --
        they really are one aggregate parameter.  GUARD: source-mode launchers now refuse at HOIST time
        when their own argument count disagrees with the metacrisp (%hk-check-argument-count).
        TEST: tests/api/test_crisp_api.py Aggregates (7 slots, four int FIELD slots) -- it had encoded the
        wrong one-16-byte-slot answer.  Needs the H100 to see the launcher run.

[ ] 134 LANE ACCESS TO A float4 VIEW OF A READ-ONLY INPUT LOSES ld.global.nc.  Found 2026-10-23 (contest BUG-002 work,
        vectorsum_lastman_wg_u8.crisp).  (make-vector input float4 :length n4) over a float `input` that is
        never written: with `&out` on the written cells, the scalar tail load `(~ input t)` is
        ld.global.nc.b32, but every float4 load through the view is plain ld.global.v4.b32 (9 of them).
        Without `&out` in the signature NOTHING is .nc -- the contest kernels (AG's and mine) were all
        written that way, so no contest entry has had read-only loads.  BUG 125 (endeavour 186) fixed .nc
        through views -- and the retyping hypothesis first written here was WRONG: 186's own float4 views
        are .nc (03-readonly-view-metal: 10 x ld.global.nc.v4).
        CAUSE (traced 2026-10-23, put_temp_files_here/192-spike/b134/): codegen is right -- the view load is
        `load <4 x float> ... !invariant.load` before opt.  When the kernel then uses LANES of the float4
        (x~ y~ z~ w~) instead of the whole value, LLVM -O3 narrows the vector load to scalar lane loads
        (`%comp_0 = load float ...`) and DROPS !invariant.load; llc's load/store vectorizer re-merges them
        into a plain ld.global.v4.  A kernel that stores the whole float4 keeps .nc (v3 probe).
        FIX: endeavour 192's post-opt provenance pass (load -> base kernel argument) re-applies
        !invariant.load to loads from read-only arguments -- the same walk that places :cache hints.

[x] 135 FIXED (2026-11-01, in the overlays) -- 154-nvidia-perf/03-wgmma-two-warpgroups IS MMA_WRONG ON AN H100 PCIe (C all zeros, 32768 mismatches).
        Observed 2026-10-24 on a RunPod H100 PCIe, driver 595.91.07, during endeavour 192's full CUDA run.
        Identical on main @ a2983e5c (pre-192) built beside it on the same pod, so not caused by 192.
        Cause unknown -- not investigated.  Unknown whether it ever passed on a PCIe part (154's runs were
        on SXM?); the other 154 specs pass.  Also seen in that full run: 122/07, 128/13, 128/14, 170/43
        (libdevice FFI hoists) failed "execution failed (Code 1)" but pass when run singly on both
        builds -- order / environment, not a compiler change.
        ALSO ON AN H100 NVL, 2026-11-01, same driver 595.91.07 (endeavour 204's pod), so not PCIe-specific.
        3 of 3 runs fail on each of 5abdc2bf, fd3c62ed and 47d68e47 built side by side; the .ptx is
        byte-identical across all three, so 202-204 did not cause it.  The spec's own header records
        timing measurements on an H100 NVL, which suggests it worked then.  So either a compiler change
        since 154 or a driver change.  Next rental: build cb3b7199 (where the spec arrived) first; if that
        fails too, the driver is the suspect.  The rest of 140 and 154 pass on the same pod.
        ROOT CAUSE (2026-11-01, H100 80GB HBM3, driver 595.91.07): THE KERNEL NEVER LAUNCHES.  Not a miscompile,
        not the driver.  cuLaunchKernel returns "too many resources requested for launch"; the generated
        harness prints that to stderr, carries on, prints "Kernel executed successfully", and compares the
        untouched zero-filled C.  Proof: a store at the first instruction of the entry never reaches C.
        Git bisect (each step run twice, all unanimous): last good f84b1189, first bad c11e80ce (CAS lowering
        #40).  184 moved allocas to the entry block, SROA then promoted the accumulators, and registers per
        thread went 168 -> 246 (252 at 970d4faa).  184 only exposed it: that change is correct.
        Measured at 288 threads, adding .maxnreg by hand to the .ptx at 970d4faa: 166 launches and is
        MMA_CORRECT; 180, 200, 220, 226-228, 232, 240 and 252 are refused.  168 launches (f84b1189).  The ceiling
        is therefore 168-179, well under 65536 / 288 = 227, so per-CU register arithmetic does not predict it.
        TWO ISSUES.  (1) The harness swallows a failed launch: %cuda-emit-launch-lambda, whose docstring says
        the error "surfaces at the cuCtxSynchronize below".  It does not.  A failed launch can therefore pass
        any spec whose expected output equals the buffer's initial contents.  Suite logs do not record the
        harness's stderr, so past runs cannot be audited for this.  (2) The compiler gives ptxas no workgroup
        size, so this kernel cannot launch at all.
        FIX (2026-11-01, overlays): the launch goes through CUDA_CHECK, and a resource refusal
        also says what to do.  A compile-time workgroup above 256 threads gets .maxntid, and ptxas then holds
        154/03 to 168 registers by itself.  The threshold is deliberate: stamping every
        kernel changed the code of 229 of 408 and raised registers in 106, some from 32 to 64.  With the rule,
        400 of 408 kernels match 970d4faa byte for byte; the other 8 are above 256 threads or new specs.  The
        design's (max-registers N) and (warn-max-registers N) are implemented; N becomes .maxnreg.
        VERIFIED ON METAL, H100 80GB HBM3, driver 595.91.07, 0c6881bd.  154/03 as written: .maxntid 288, 168
        registers, MMA_CORRECT.  With (occupancy-target nil): 252 registers, exit 1, the hint and "too many
        resources requested for launch", no "Kernel executed successfully".  Adding (max-registers 166): 166
        registers, MMA_CORRECT.  Full CUDA audit: 1725 of 1729, 217 hoists, none skipped, none refused at
        launch.  The 4 failures are BUG 152, in the libdevice specs.

[x] 136 FIXED (endeavour 193, 2026-10-25) -- die IS A SILENT NO-OP ON L0 -- and so are r-t-assert and every --runtime-checks bounds check.
        FIX: die no longer lowers to llvm.trap.  It claims the module-scope @__crisp_die_record (CAS) and
        returns; every caller of a function that may die checks the thread's die flag and returns too
        (src/codegen.lisp, %193-emit-die).  The bounds checks go through the same lowering
        (%handle-die-intrinsic).  Verified on BMG and H100 (tests/spec/193-logging-output/01-04, 23); CI
        pins it with tests/spec/193-logging-output/logging-output.unit.lisp and validate-has-die-check.
        Found 2026-10-24 (logging-output endeavour probes, put_temp_files_here/logging-probes/FINDINGS.md).
        OBSERVATION: %handle-die-intrinsic (src/codegen.lisp) emits a call to llvm.trap.  In the .spv the
        die branch is a bare OpUnreachable -- the trap is gone (whether opt or llvm-spirv dropped it was not
        determined).  OpUnreachable is undefined behaviour, and IGC treats the branch as impossible: probe
        p1-die.crisp (4 threads, thread 2 does (die), then every thread stores 7.0) gives
        BUFFER out: 7 7 7 7 on BMG -- thread 2 did not halt.
        SCOPE: everything that lowers through die -- user die, r-t-assert / r-t-assert-0 (when compiled),
        and the --runtime-checks bounds checks in codegen (make-vector / make-cell reinterpretation,
        tensor index).  CUDA is NOT affected: trap halts there (H100 probe: LAUNCH_FAILED, sticky ctx).
        WHY NO TEST CAUGHT IT: 078/21-runtime-checks validates only that llvm.trap appears in the LLVM-IR
        (validate-has-llvm-trap); nothing runs a failing check on metal.
        LIKELY FIX (hypothesis): the logging-output endeavour redefines die's lowering -- on SPIR-V, return
        and unwind (early-returned threads count as arrived at later barriers on BMG, measured).  A metal
        spec that trips a check and observes the halt should come with it.

[ ] 137 UNDER --differentiate A FAILED _GRAD COMPANION LEAVES A MALFORMED FUNCTION IN THE MODULE (invalid IR).
        Found 2026-10-25 (endeavour 193, CI --differentiate pass of 193/32).  No logging needed to reproduce:
        put_temp_files_here/193/p-empty/void-call.crisp -- a void def-function (ulong => nil) whose body is
        (when (= i 3) (sink i)), where SINK is another void function.
        OBSERVATION: %active-scalar-vars' default clause (an unknown call: every argument is active) makes the
        ulong I active, so n-fp=1 and a _GRAD companion is generated for a function with no return.  Its
        compile fails ("Cannot resolve type to LLVM: NIL"), the log says "Unregistering; will error if called
        from a differentiable kernel" -- but the partly built LLVM function (PASS-ON_GRAD, returning double, its
        last block without a terminator) stays in the module, so the whole _grad module is invalid IR
        (llvm-as: "expected instruction opcode").
        The default clause's own comment says a spuriously active int "just gets a 0-gradient slot"; for a
        VOID function that slot has no type, and the failure is not contained.
        LIKELY FIX (hypothesis): on a failed companion compile, delete the half-built LLVM function
        (LLVMDeleteFunction) as well as unregistering it; and/or skip the companion for a void function whose
        only active params are integers.

[x] 138 FIXED (endeavour 200, folded into src/ 2026-10-30) -- ON PTX, ash AND popcount LOWER TO OUT-OF-LINE noinline HELPER CALLS (perf; the BUG 120 workaround is applied to every backend).
        UPDATE 2026-12-31 (BUG 120): the SPIR-V noinline is lifted too; the spec's SPIR-V validator is now
        validate-spv-200-helpers-inlinable.
        FIX 2026-10-30: %185-helper-call adds noinline (and SPIR_FUNC) only on SPIR-V; the hypothesis held.  The
        sort_v2 PTX went from 66 call.uni to 0 (even split-nibble inlined).  Suites: unit, E2E 1620/1620, negative
        403/403.  Spec: tests/spec/200-sort-contest/01-ash-popcount-inline-on-ptx-metal.crisp (PTX inline, SPIR-V
        DontInline, metal values on BMG).
        Found 2026-10-25 (histogram_v2 contest, reported by AG; reproduced: put_temp_files_here/hist_cases/bugs/a-ash.crisp).
        OBSERVATION: (+ (logand (ash w -8) 255u) (popcount w)) compiled --ir-target=ptx gives
        call.uni __crisp_ash_uint and call.uni __crisp_popcount_uint in the kernel body.  With a single constant
        shift in the module, LLVM's IPO folds the count into the helper (shr.u32 %r, 8) but the call remains, so
        ptxas cannot fuse (logand (ash w -8) 255u) into bfe.u32.  With two different counts (a-ash2.crisp) the
        helper takes the count at run time (shr.u32 %r4, %r1, %r3 plus the sign handling).  Results are correct.
        CAUSE: %185-helper-call (src/codegen.lisp) adds the noinline attribute unconditionally; only the
        SPIR_FUNC calling convention is gated on (eq *target-backend* :spirv).  The noinline exists for BMG
        (BUG 120 family, zeModuleCreate failures when inline) -- nothing says PTX needs it.
        WORKAROUND in the contest kernels: (logand (/ w 256u) 255u) gives bfe.u32.
        LIKELY FIX (hypothesis): add noinline only when (eq *target-backend* :spirv); check the IR corpus
        is unchanged on SPIR-V and the PTX for 185's specs shows inline shr/popc.

[ ] 139 A => nil def-function WHOSE IF HAS A VALUE BRANCH AND A VOID BRANCH EMITS `store void` (invalid IR; llc fails).
        Found 2026-10-25 (histogram_v2 contest, histogram_lastman_run16.crisp, reported by AG; reproduced:
        put_temp_files_here/hist_cases/bugs/b-nil-if.crisp).
        OBSERVATION: in a (=> nil) function, (if (= w 0u) (atomic-add! (~ s 0ul) 4u) (progn (bump 1ul s) (bump 2ul s)))
        where BUMP is a void def-function.  The analyzer accepts it; codegen allocates %if_result as i32 from
        the then-branch, and the else-branch stores its (void) call result into it:
            store void <badref>, ptr %if_result, align 8
        llc: "void type only allowed for function results".  (AG's report said phi; it is the if_result slot.)
        The if is in statement position -- its value is never used (the function returns nil).
        WORKAROUND: declare the helper => uint so both branches yield uint.
        LIKELY FIX (hypothesis): when either branch's type is void (or the if is not in value position),
        do not create / store the if_result slot; alternatively the analyzer types such an IF as void.

[ ] 140 CUDA HOIST SIZES uchar / ushort (and char? short?) SHARED SCRATCH AT 4 BYTES PER ELEMENT -- %hoist-elem-type-bytes never sees "uchar".
        Found 2026-10-25 (histogram_v2 byte-counter kernel; reproduce: put_temp_files_here/hist_cases/hbyte.crisp with
        c8 declared as (make-scratch-vector smem8 65536), smem8 = (vector uchar :address-space :local ...)).
        OBSERVATION: the generated _CUDA.cu says "LOCAL scratch tensor: c8 (rank=1, unsigned char, 65536 elems,
        262144 bytes ...)" and the next local cell lands at shared offset 262144 -- over the 228 KB H100 limit, so
        the launch cannot succeed.  Declared as uint x 16384 and viewed with (make-vector c32 uchar :length 65536)
        it is sized 65536 bytes, correctly (the workaround the contest kernel uses).
        CAUSE: %hoist-elem-type-bytes (src/hoist-cuda/main.lisp) matches the C++ name, and lists "uchar" / "ushort",
        but crisp-type-to-cpp-type (src/hoist/codegen-base.lisp) emits "unsigned char" / "unsigned short", which fall
        to the (t 4) default.  Both the launch request and the per-tile offsets use the same table, so addressing is
        consistent -- the cost is over-allocation (4x uchar, 2x ushort), not wrong results, until it exceeds the limit.
        Not checked: what "char" / "short" map to, and whether the L0 hoist's sizer has the same table.
        LIKELY FIX (hypothesis): add "unsigned char" / "signed char" -> 1 and "unsigned short" -> 2 to the table.

[ ] 141 BMG MIS-EXECUTES A LOOP THAT HOLDS A return-from-loop WHEN THE LOOP ALSO HOLDS A BARRIER, OR A WARP
        COLLECTIVE INSIDE A NESTED LOOP -- correct LLVM IR, wrong answer.  (Worked around in endeavour 194.)
        Found 2026-10-26 (endeavour 194).  Probes: put_temp_files_here/194/probes/zz-probe-*.crisp (L0, bmg profile,
        global = local = 32, BMG's 16-lane subgroups).
        OBSERVATIONS (each against an otherwise identical control that is correct on BMG):
          * barrier: thread 31 stores lid into a 1-element scratch vector, sync-workgroup, every thread reads it.
            In a 3-iteration dotimes: 31 everywhere (zz-probe-loops, `sa`).  The same loop plus
            (when (= i 99ul) (return-from-loop)) -- an exit NEVER TAKEN: 0 everywhere, even when read inside the
            loop on iteration 0 (zz-probe-barrier-exit, zz-probe-barrier-exit2).
          * nested collective: reduce-warp (a dec-times-by-half+ loop of shuffle-xor) of a lane-0-only value
            inside a dotimes with a warp-uniform return-from-loop: lanes 0-7 and 8-15 of one subgroup end with
            DIFFERENT sums (its 3 8 3 8; spec 194/06 first cut).  Controls, both correct: the same reduce-warp in
            a loop with no return-from-loop (zz-probe-reduce-exit `ia`), and a hand-unrolled butterfly in the
            early-exit loop (`ib`).  A FLAT shuffle in an early-exit loop is correct (194/04, zz-probe-warp-exit).
        The LLVM IR was read for 194/04, /05, /06: loop structure, the exit edge, the barrier calls and the
        butterfly are as written.  Not checked: the SPIR-V itself (no spirv-val / spirv-dis on this machine), the
        same kernels on PTX/CUDA (no NVIDIA here), and whether a nested loop WITHOUT collectives is affected.
        CAUSE (hypothesis, unverified): IGC's handling of a loop with more than one exit -- an unstructured exit
        edge -- around barriers and subgroup operations; the cousin of BUG 109.
        WORKAROUND (194, decisions D-194-6 / D-194-7): a barrier stays refused in ANY loop holding a
        return-from-loop (every target); on SPIR-V a warp collective in a nested loop or behind a call inside
        such a loop is refused.  PTX keeps the full relaxation (a warp-uniform exit keeps collectives legal).
        NEXT: run the probes on an H100 to see whether PTX is affected; get spirv-val; try lowering
        return-from-loop on SPIR-V as a done-flag (no second exit edge) to see whether IGC then gets it right.

[ ] 142 (as-bits type val) IS UNREACHABLE FROM CRISP SOURCE -- "Unsupported form 'AS-BITS'".
        Found 2026-10-25 (prefixsum packed-word kernel).  ideal_001 documents (as-bits type val) (radix-sort examples,
        the keyword list near the end), and analysis/ops.lisp registers (def-expression-analyzer as-bits
        analyze-bitcast-expression) -- but under a CRISP.COMPILER symbol.  package.lisp does not export AS-BITS, so
        source read in :crisp-language interns its own AS-BITS, which has no analyzer.
        WORKAROUND: (as-ulong d) / (as-double w) -- an as-XXXX cast between different categories is a bitcast
        (analyze-cast-expression).
        LIKELY FIX: export AS-BITS from crisp.compiler and import it into crisp-language like as-ulong et al.
        (a defpackage change: cannot be done from an overlay).  Then a spec for both (as-bits ulong 1.5d) and
        (as-bits double ...).

[ ] 143 A LET BINDING NAMED `T` (OR ANY CL SYMBOL) FAILS WITH A PACKAGE-LOCK ERROR, NOT A CRISP ERROR.
        Found 2026-10-28 (matmul_v2 transpose kernel, endeavour 196).
            (let ((T (make-scratch-matrix half (64 64)))) ...)
        dies with "Lock on package COMMON-LISP violated when interning T_FROM_TRANSPOSE_B_1 while in package
        CRISP-LANGUAGE".  Pass 1 names the implicit scratch argument <binding>_FROM_<kernel>_<n> and interns it
        in the binding symbol's package -- which for `T` is COMMON-LISP.
        WORKAROUND: name it anything else (`tile`).
        LIKELY FIX: intern the implicit-argument name in crisp-language explicitly, or refuse a binding that is a
        CL constant (T, NIL) with a Crisp message naming the binding.

[ ] 144 CHECK-FAIL-FLAGS ON A CRLF SPEC CARRY A TRAILING CR INTO THE LAST FLAG.
        Found 2026-10-28 (endeavour 196).  tests/run-error-specs.lisp read-check-fail-flags splits the header on
        spaces and trims only spaces, so on a CRLF file the last token keeps its \r.  Observed: a spec ending
        `--hardware-profile=h100` failed with 'Hardware profile "h100" not found ... Known profiles: BMG H100'
        (the name was "h100\r"); the same flags typed in a shell compile fine.  The 196 specs are LF now.
        UNVERIFIED and worth checking: what `--ir-target=spv\r` or `--differentiate\r` does -- a flag the CLI
        does not recognise is silently ignored, so a CRLF negative spec whose LAST flag is the target could be
        passing on the default target (CHECK-FAIL would then pin the wrong refusal).
        LIKELY FIX: trim #\Return (and tabs) in read-check-fail-flags; the spec runner's own directive readers
        may want the same look.
        CONFIRMED 2026-12-25 (endeavour 228): "--differentiate\r" IS silently ignored -- a CRLF negative spec
        compiled its forward kernel and passed nothing it meant to test.  The CLI half is BUG 215.

[x] 145 FIXED (endeavour 200, folded into src/ 2026-10-30) -- A while WHOSE TYPE IS ASKED FOR DIES WITH A RAW ETYPECASE DUMP.
        Found 2026-10-30 (sort_v2 onesweep look-back).  semantic-while was missing from semantic-node-type and
        semantic-node-source-location (src/analysis/core.lisp).  A while that is the LAST form of a let body (the
        let takes its type from it) fell through the ETYPECASE and printed the whole semantic tree as the error.
        The prefix-sum contest kernel's while never hit it: its type was never asked for.
        FIX: two wrappers in overlays/crisp-compiler-overlay.lisp; FOLD = add the two clauses.
        2026-10-30, later: found through a door that should not have been open -- an AUTHOR's while (BUG 148).
        With while compiler-internal (%while), and sync-wait's %while never the last form of a let, nothing
        reaches this any more.  The two clauses are still right for the node; fold them anyway.  The spec that
        exercised it (200/02-while-ends-a-let-body-metal) was deleted -- it tested the door.

[x] 148 FIXED (endeavour 200, folded into src/ 2026-10-30) -- AN AUTHOR COULD WRITE while.  CRISP IS NOT TURING-COMPLETE.
        Found 2026-10-30 (Chris, reviewing endeavour 200).  The while analyzer exists for the compiler's own spin
        (sync-wait, commit 3a5958c8) but was registered for crisp-language::WHILE too, so user code compiled an
        unbounded loop.  Two contest kernels used it (05-prefixsum-v2/prefixsum_lookback.crisp, committed in
        #54, and 07-sort-v2/sort_onesweep.crisp), and I wrote it into docs/writing-crisp.md as a feature.
        FIX: the analyzer is registered only as crisp.compiler::%while; sync-wait expands to %while; an author's
        while is "Unsupported form ... every Crisp loop is bounded" (a *unsupported-form-hints* entry), and ANF
        refuses it the same way under --differentiate (A|D runs before the forward is analyzed).  A %while that
        reaches ANF is an internal error: the compiler may hide a spin only inside a form that is opaque to ANF
        and has a VJP.  Specs: 200/errors/01-unbounded-loop-refused, 02-unbounded-loop-refused-differentiate.
        OPEN: the two look-back kernels no longer compile -- they need a sanctioned form (endeavour doc).

[x] 149 FIXED (endeavour 200, folded into src/ 2026-10-30) -- AN ARRIVAL SYNC COULD NOT BE DIFFERENTIATED.
        Found 2026-10-30 checking whether sync-wait's hidden while survives --differentiate.  It never got that
        far.  Every arrival-sync spec skipped --differentiate ("no &out param"), so none had been tried.
          * make-arrival-sync: "Expected (CELL INT ADDRESS-SPACE GLOBAL) but inferred (CELL INT LOCAL)".  ANF's
            make-scratch-cell clause rebuilt the form as (make-scratch-cell TYPE), DROPPING :address-space
            :global -- for every global scratch cell in every differentiated kernel, not just this one.
          * then "No matching function overload found for ~ with argument types (FLOAT)": the walk treated the
            handle's %construct-struct as a differentiable struct and gave the counter CELL a scalar adjoint
            0.0 that shadowed its paired scratch adjoint.
          * sync-arrive / sync-wait: "Function PROGN is not differentiable" -- ANF expanded them, and the
            hand-written accessor arrival-sync-handle-counter is (progn (declare ...) (%extract-struct-member ..)).
        FIX: ANF keeps make-scratch-cell's arguments; sync-arrive / sync-wait stay unexpanded and opaque in ANF,
        with VJPs -- the mirror of a wait is an arrive and of an arrive a wait (the adjoints flow the other way);
        %construct-struct of an ARRIVAL-SYNC-HANDLE is inert.  Spec: 200/02-arrival-sync-differentiates-metal
        (VERIFY-AUTODIFF on BMG, data crossing workgroups through the sync: analytical 12.0, numerical 12.02).
        NOTE (not fixed): global scratch is zeroed ONCE per program, so an arrival sync is good for one launch
        per program run -- a second launch finds the counter already at its count and does not wait.

[ ] 150 SPEC RUNNER: UNDER --use-binary A TEST-WITH[--ir-target=spv] VALIDATOR IS "not found".
        Found 2026-10-30 running CI's differentiate pass locally (run-specs --use-binary --differentiate
        --skip-unit-tests): 1622/1624, the two failures "Validator fn VALIDATE-SPV-RELAXED-LOAD-STORE not found"
        (195/01, validator in tests/run-specs.lisp) and "... VALIDATE-SPV-200-HELPERS-NOINLINE not found" (200/01,
        in overlays/spec-runner-overlay.lisp).  Both validators PASS in the in-process runner, with and without
        --differentiate.  Probably invisible on CI because its Linux runner skips SPIR-V.  Not chased: the lookup
        (run-specs.lisp ~2448) is fboundp on a symbol read by read-from-string in extract-test-directives.

[ ] 146 BMG: A ULONG LOOP COUNTER ACCUMULATED THROUGH (to-uint k) RETURNS GARBAGE IN THE HIGH BITS (BUG 120 family).
        Found 2026-10-30 (endeavour 200, writing spec 200/02).  Each thread i sums 0 .. i:
            (let ((k 0ul) (acc 0u)) (while (<= k i) (set! acc (+ acc (to-uint k))) (set! k (+ k 1ul))) ...)
        BMG (Arc B580, OpenCL and L0) returns 0 3762290689 3758096386 3755999235 for 0 1 3 6.  A dotimes over a
        ulong with the same (to-uint kk) is equally wrong; a UINT counter (compare (to-ulong k) i) is right.
        The pre-opt IR is correct (load / trunc i64 -> i32 / add / store).  Same family as BUG 120: correct
        code, wrong on the BMG, inline in a kernel body.  Probes: put_temp_files_here/sort/whileprobe/ (w_orig,
        w_dotimes fail; w_uint passes), run with put_temp_files_here/sort/cl_sort.py's Kernel class.
        NOT YET TRIED: the optimized IR / SPIR-V of w_orig vs w_uint; routing the trunc through a helper.

[ ] 147 BMG: THE sort_v2 ONESWEEP KERNEL FAILS TO LAUNCH (CL_OUT_OF_RESOURCES, -5); EVERY SUBSET OF ITS ATOMICS LAUNCHES.
        Found 2026-10-30 (endeavour 200).  contests/gpu-mode/07-sort-v2/sort_onesweep.crisp's sort_onesweep
        compiles for SPIR-V, but clEnqueueNDRangeKernel returns -5 (Level Zero untried).  54 KB of SLM (the
        device has 128 KB; the reduce-then-scan downsweep with 53 KB runs fine), private memory 0, max WG 1024.
        Bisection (put_temp_files_here/sort/bisect/): without the while -- still -5; without the status
        atomic-store!s -- still -5; with NO global atomics -- launches.  Keeping any ONE group of global atomics
        (the mm atomic-load, the ghist atomic-loads, the ticket atomic-inc!/xchg!, the ghist atomic-add!)
        launches; removing any one group from the full set still fails.  Looks like a resource threshold
        (registers? binding table? stateless/stateful addressing?) in IGC rather than one operation.
        The contest target is NVIDIA, so the onesweep was verified on the H100 instead.

[ ] 151 A DERIVED FLOAT TYPE KEEPS ITS TYPE AS AN ADJOINT.  (Was also numbered 150 until 2026-11-01.)
        (def-derived-type meters float :subst :ancestor) in a cell, under --differentiate:
        "Type mismatch! Expected FLOAT but inferred METERS".  Found 2026-11-01; loud, not silent.
        LIKELY CAUSE: %promote-to-float-adjoint promotes integers and enums, and leaves a derived float
        unchanged, so the _GRAD cell is (cell meters) while the local adjoint is float.  A fix needs
        the cell and tensor element rewrite, and %ad-promotes-to-double-p, not a one-line predicate.
        Integer qints are not affected.  tests/spec/202-derived-through-handles/02 carries the skip.

[ ] 152 FOUR libdevice SPECS FAIL ON A POD WITH CUDA 12.8: "a PTX JIT compilation failed".
        122/07-ffi-libdevice, 128/13-sin-ptx-metal, 128/14-sin-fast-ptx-metal, 170/43-approx-metal-cuda.
        Observed 2026-11-01, H100, driver 595.91.07, toolkit 12.8, 0c6881bd; each also fails when run alone.
        They stop at cuModuleLoadData, before any launch, so BUG 135's fix is not involved.  For 122/07,
        ptxas: "line 10; fatal: Parsing error near '.nvvm'", at
            .extern .func (.param .b32 func_retval0) llvm.nvvm.tanh.approx.f32
        The name is called once, from code that came in with libdevice, and LLVM 21's NVPTX backend passes it
        through as a plain function.  Removing the declaration only moves the error to the call.
        Same spec, same compiler, with the libdevice.10.bc from nvidia/cuda:12.4.1: no such name, and ptxas
        accepts it.  So it comes from the pod's 12.8 libdevice, not from a compiler change.  Only 122/07 was
        traced; the other three fail the same way and are ASSUMED to share the cause.
        Note BUG 135's text saw these same four on 2026-10-24 failing in a full run and passing alone, as
        "order / environment".  Which toolkit that pod had is not recorded.
        DECIDED 2026-11-01: rent a pod image with a 12.4 toolkit when these four matter, and leave lowering the
        intrinsic until a newer toolkit is needed.  The scripts take the toolkit from the rented image, so on a
        12.8 image these four are expected failures.

[ ] 153 FLOAT != IS FALSE WHEN AN OPERAND IS NaN.
        src/codegen.lisp: (def-comparison-codegen semantic-neq +llvm-int-ne+ +llvm-real-one+ ..).  fcmp one is
        ORDERED not-equal, so (!= x x) is false for a NaN, and so is (!= 1.0 NaN).  IEEE and C say true.
        Found 2026-11-01, on BMG: endeavour 206's NaN test encoded NaN as 0.  Anything using (!= x x) as a NaN
        test silently gets false.  LIKELY FIX: +llvm-real-une+, one word, but it changes every float !=, so it
        needs a decision and a look at what the change does to generated code.  206 tests (= a a) instead.

[ ] 154 A STRIDE INSIDE A def-grid-function CANNOT BE DIFFERENTIATED, AND THE ERROR NAMES SET!.
        A plain kernel calling a plain grid function that holds a loop-vector-stride, with no microfloats in
        sight, fails under --differentiate with "Function SET! is not differentiable".  Loud, not silent.
        LIKELY CAUSE: %expand-stride-macros-in-form rewrites strides in the kernel's own forms, and a stride
        inside a grid function is never seen.  reduce-vec had the same symptom with a macro, and 206's
        fake-quant-NAME is a macro expanded there for the same reason.  Found 2026-11-01.

[ ] 155 THE FULL E2E SUITE SEGFAULTS INTERMITTENTLY (rc 139), AT A DIFFERENT SPEC EACH TIME.
        `sbcl --script tests/run-specs.lisp` died 3 times in 7 full runs on 2026-11-03/04:
          - once AT EXIT, after printing 1759/1759;
          - once mid-suite in 124-ad-issues, with a 2314-job compile corpus running in parallel;
          - once mid-suite in 176-reduce-multi (18-grid-reduce-dependent-metal, Default pass), with
            nothing heavy alongside.
        Each crashing directory passes alone, and the other four full runs passed (1759/1759 before 207's last specs; 1766/1766 after).  No
        "heap exhausted", GC or control-stack message precedes the crash; the log just stops.
        HYPOTHESES (untested): a foreign-memory fault in LLVM-C.dll late in a long single process (the
        suite compiles ~1766 specs in one image), or SBCL 2.5.11 on Windows under load.  First seen
        right after endeavour 207's overlay work, but 207's changes are compile-time Lisp and the
        corpus is byte-identical across the fold, so the timing may be coincidence.
        TO TRY: run the suite in halves (--filter) to see if it needs the long process; watch the
        process's memory; check CI (Linux), which has not been seen to crash.

[x] 156 FIXED (endeavour 208, 2026-11-06) -- A RING AWAIT WAITS ON THE WRONG PHASE WHEN A TILE'S STEPS ARE NOT A MULTIPLE OF THE RING COUNT.
        (await (ring-get BAR slot)) takes its parity from its own per-site visit counter:
        lap = visit div ring-count (codegen.lisp, generate-node-ir semantic-nvvm-tma-wait).  That assumes
        the site walks the slots in order, slot = visit mod ring-count.  Kernels index the ring with
        (mod grid-k R), and grid-k restarts every output tile of a tile-stride.  So when a CTA does more
        than one tile and steps-per-tile is not a multiple of R, the second tile's await uses the wrong
        parity: it passes a phase that has not completed, and the full / empty protocol comes apart.
        OBSERVED (endeavour 208, B200, 2026-11-05): the pipelined NVFP4 kernel (4 K-steps, ring 3) faulted,
        "unspecified launch failure".  Isolated by probes (put_temp_files_here/208/p4/probes):
          - one tile per CTA passes (q2, q3: 1 and 2 steps on ring 3);
          - several tiles per CTA fault (r1: 1 step on ring 3; p2 / p3 / spec 16);
          - the same kernels pass on ring 4 (4 steps) and ring 1 (s1, s2).
        Every earlier pipelined spec (04, 05, 11, H100 contest kernels) used 8 steps on a 4-slot ring,
        which is why nothing caught it.  Not block-scaled specific: bf16 spec 04 with K = 3 x 64 would
        do the same.
        Worked around in spec 16 (ring 4).  The compiler accepts the faulting kernel silently.
        THEORIES for a fix (none tried): (a) take the parity from the slot index the kernel passes, with a
        per-slot lap counter (needs the slot value at the await, which ring-get has); (b) refuse at
        compile time when steps-per-tile is a compile-time constant that R does not divide; (c) document
        that a ring's index must be a running count, not a per-tile one.
        FIX 2026-11-06 (theory (a)): the await keeps ONE PHASE BIT PER SLOT in an entry-block i32 --
        phase = init XOR ((bits >> slot) & 1), then the slot's bit flips -- which is the mbarrier's own
        state whatever order the slots are visited in.  The slot is (address - ring base) / 8; the
        analyzer passes the ring base in the node's :phase; a ring over 32 slots is refused.  For slots
        visited in order the bit equals the old lap mod 2, so working kernels are unchanged (IR corpus:
        only the 13 warp-specialized ring kernels moved).  On a B200: spec 16 back on 3 slots (now its
        regression), spec 04 on 3 slots, and the three faulting probes are all MMA_CORRECT.  The H100
        wgmma kernels share the await and are checked in the benchmarking pass.

[x] 157 FIXED in overlay (endeavour 209, 2026-11-06) -- A PERSISTENT 1-D GRID LEAVES MOST WORKGROUPS IDLE UNDER A RANK-2 TILE-STRIDE.
        tile-stride's default lowering strides each tile dimension by that dimension's own group count
        (START_i = GID_i, STRIDE_i = NG_i; control.lisp %expand-workgroup-strided-outer-loop-with-ts-syms).
        A kernel declaring (global-size :set-to N) is launched as ONE row of workgroups, so NG_1 = 1 and only
        the workgroups whose x id is below the number of tile ROWS own any tile.  Results are correct, so
        nothing caught it.
        OBSERVED (endeavour 209, B200, 2026-11-06): the persistent tcgen05 kernels (148 workgroups, 128 x 256
        tiles) ran 3.8x slower than a one-workgroup-per-tile launch at 4096 and 2.3x at 8192 -- exactly
        148/32 and 148/64 with overlap gains.  208's specs never showed it (2 workgroups, 2 tile rows).
        FIX (overlay, appended): %ts-persistent-grid-p reads the declaration; a rank-2 compile-time
        tile-stride in such a kernel takes endeavour 144's flat column-strip walk
        (%expand-tile-stride-swizzled), at the profile's measured strip width or 1.  It flattens the
        workgroup id over every grid dimension, so coverage is exact for any launch shape.  Rank 3 there
        warns.  Specs: 209/01 (a 2 x 2 tile grid over 4 workgroups records which workgroup computed
        each tile: 0 2 1 3 pattern; fails with CRISP_TILE_VISIT=linear) and 209/02 (positive control:
        a declared tile grid keeps the per-axis walk).  IR corpus: only kernels with a fixed global size
        and a rank-2 tile-stride (incl. matrix-multiply-tile-stride) moved -- 208's tcgen05 specs among
        them, so they are re-verified on a B200.  Suites green.

[x] 158 FIXED (endeavour 210, 2026-11-08; folded into src/ 2026-11-09) -- A STORE'S :transformF WAS SILENTLY DROPPED ON EVERY MMA ACCUMULATOR (F-210-1).
        ideal_001.md names `store-tile ... :transformF #'f` as the third fused-epilogue site, but only the
        generic tile store implemented it.  The accumulator store analyzers (208's tcgen05 store-tile, 196's
        analyze-store-tile-mma for wgmma / register tiles) read only the tile coordinates and ignored every
        option.  On a tcgen05 or wgmma accumulator the kernel compiled to PTX BYTE-IDENTICAL to the plain
        store (relu-less results, no diagnostic); on an exploded register tile it died as "Unknown variable
        C-TILE".  Found 2026-11-08 while scoping F-209-2 (put_temp_files_here/210/item2/findings.md).
        FIX (overlay): %210-store-front fronts 208's two store analyzers.  tcgen05: the function is applied
        to each element read from tensor memory (%tcgen05-store-rewrite-origin, *210-store-transform*),
        refused on the :via :tma store; wgmma / fragments: copy + map-elements! + store; exploded register
        tiles: the same per fragment in %explode-rewrite-body-form.  Any other option on an accumulator
        store is now refused.  Specs 210/02-07 (MMA-SCALE 3 + validate-ptx-transform-scale3; 05 / 06 the
        150 relu values; 06 verified on the BMG), errors/01, 02, 04.

[ ] 159 THE BACKWARD IGNORES A STORE'S :transformF -- A SILENTLY WRONG GRADIENT (F-210-2).  REFUSED BY NAME, NOT FIXED.
        `(store-tile-at tile OUT (0) :transformF #'sq)` under --differentiate: the _GRAD kernel is
        byte-identical to the same kernel's without the transform, so dX = dOUT instead of 2 X dOUT.  The
        store-tile(-at) backward clauses (generate-backward-walk -> %gfw-tile-at-backward-form, the
        register-tile store backward) never read the store's options; nothing in autodiff.lisp mentions
        :transformF.  111/08 never exposed it: its data is ulong, nothing to differentiate.
        NOW (endeavour 210, D-210-6): generate-backward-walk refuses a store with a FLOATING :transformF
        by name, pointing at map-elements! before the store (which has a VJP).  Spec 210/errors/03.
        TO FIX: the backward of y = f(x) on the way out is adj_x[i] = f_GRAD(x[i], adj_y[i]) -- the
        _GRAD twin map-elements!'s VJP already uses -- which needs the store's pre-transform values (the
        tile, or the accumulator, at the store) kept for the backward.

[ ] 160 THE `#(...)` PRIVATE VECTOR LITERAL IS NOT IMPLEMENTED, THOUGH ideal_001.md MARKED IT ✅.
        Found 2026-11-08 (endeavour 210 item 4, trying a register-light store fallback): a `#(a b c d)`
        in a kernel is "Unsupported form" in the analyzer; no spec uses one; `literal-vector` (the type
        function the section names) is defined nowhere.  `##(...)` device vectors (2-4 wide) are a
        different construct and work.  DOC FIXED 2026-11-09: the section is now 📝 with a note.
        Not needed by anything today; a runtime-indexed per-thread array would have been one way to keep
        an accumulator in local memory on purpose (F-209-8).

[ ] 161 AN UNKNOWN KERNEL DECLARATION IS ACCEPTED SILENTLY.
        Found 2026-11-08 (endeavour 210 item 4): `(declare (even-colums C))` -- a typo of D-210-7's
        `(even-columns C)` -- compiles without a word, so the declaration a kernel's author meant simply
        does nothing.  Any misspelled declaration behaves the same.  A warning (or error) for a
        declaration no analyzer reads would catch it; the set of known declarations is spread over the
        analyzers, so the list has to be gathered first.

[ ] 162 IN-PROCESS CODEGEN DEPENDS ON WHICH SPECS RAN BEFORE -- THE SAME KERNEL COMPILES DIFFERENTLY.
        Found 2026-11-11 (endeavour 215): tests/spec/215-tcgen05-vector-stores/01 compiled in-process by
        run-specs ALONE (--filter=215-tcgen05) vs AFTER 210-tcgen05-misc/02 + /03 (the two :transformF
        specs; --filter=tcgen05-store reproduces) gives different PTX: 2287 vs 2029 lines, 325 vs 69 .b64
        registers, the 197 pair arm's <2 x float> stores as packed st.global.b64 (cvt/shl/or each pair)
        instead of st.global.v2.b32.  Both are correct; the leaked state makes WORSE code.  Also
        *tma-mbar-counter* (src/codegen.lisp) is never reset, so mbarrier globals are numbered by image
        history (__crisp_mbar_3 vs _1) -- cosmetic, but the same family.
        NOT YET LOCATED: no triple / transform leaked into the kernel (no 3.0 multiply), and the runner
        sets no compile special except from the command line.  Suspects: state 210's :transformF path
        leaves behind (a def-function registry entry, a type / struct cache) that changes the IR the
        rewrite produces.  The exe (fresh process per file) is unaffected, so submissions and the IR
        corpus are not; in-process spec results are.  215/01's validator accepts either spelling of the
        8-byte pair store meanwhile (comment cites this bug).
        Evidence: put_temp_files_here/215/validated-group.ptx vs validated-f32.ptx.
        MORE, 2026-11-15 (0.5 prep): it is not only spec-ordering, and it now reaches USERS -- the
        compile API's helper is a long-lived process, so Python compiles are "in-process".  The SAME
        source compiled repeatedly: the FIRST compile in a process (= every CLI run = the first API
        compile) differs from every later one, which are stable.  square_scale (sm_75): first 25210
        bytes / 112 .b64 regs / 10 ld.global + 5 st.global (looks unrolled ~4x); later 22396 bytes /
        33 regs / 2 + 1.  Here the FRESH process makes the heavier code, so "the exe is the reference"
        is not established either.  Reproduces in-process via compile-sources
        (put_temp_files_here/libdevice/residue.lisp), so it is compiler state, not the API layer.
        Evidence: put_temp_files_here/warmcold/ (NOTES.md, sq.cold.ptx, sq.warm.ptx).

[x] 163 A cp.async RING'S await WAITED FOR NOTHING IN THE LAST K ITERATIONS -- A SILENT STALE READ (F-217-2).
        Found 2026-11-13 (endeavour 217): matmul_v2 v11 passed GPU MODE test mode and the A100 leaderboard
        but failed L4 ranked validation.  (await (ring-get bars slot)) on a :linear ring lowered to ONE
        static cp.async.wait_group (ring-count - 1) x arrivals (= 4 for the contest's 3-slot, 2-load ring),
        which is the slot's stage only while every iteration commits a new one.  The kernel refills under
        (when more? ..), so in the last two K iterations nothing is committed and wait_group 4 waits for
        nothing: the slot about to be read may still be in flight.  On an L4 pod (put_temp_files_here/217/l4,
        GPU MODE's own eval.py + a 300-rep stress): v11 had 239 / 300 bad runs at the scored shape, 1-20
        output tiles each off by one stale K slice; the same PTX with wait_group 0 was 0 / 300 and
        bit-identical to v10.  v10 carried the bug too -- the swizzle's faster reads removed its timing
        margin.  Ranked mode rechecks EVERY rep (up to 100 per benchmark), test mode once, so a race like
        this passes test and fails ranked.
        FIXED 2026-11-13 (folded 2026-11-14): a count-correct await.  Each :linear ring keeps a per-thread
        i32 of its committed-not-yet-awaited groups (an entry-block alloca, a register after mem2reg); a ring
        load-tile's commit adds 1; await waits for the largest multiple of arrivals <= the groups committed
        after the awaited stage, capped at the old depth (a compare chain over 4 / 2 / 0), then retires the
        stage.  tests/spec/217-swizzle/06-ring-tail-await.crisp; v12 passed L4 ranked (971198, 3518.9 us) and
        A100 (971199, 2016.3 us).  Unexplained, and moot under the fix: K = 64 / 96 (the FIRST iteration
        under-waits there) never failed on either GPU.

[x] 164 A FLOAT USED AS A CONDITION EMITS INVALID IR -- llc DIES INSTEAD OF A PUN OR A DIAGNOSTIC.
        FIXED 2026-12-08 (endeavour 219, D-219-2, overlay): a float condition is REFUSED ("write the
        comparison you mean") in the if analyzer, which when / unless / cond / and / or all reach, and in
        `not`.  tests/spec/219-bool-and-not/errors/02, 03, 06.
        Found 2026-11-18 (bool audit of ideal_001 "Other Basic Types"):
            (def-function f (x) (declare #'(float => int)) (if x 1 2))
        emits `%ifcond = icmp ne float %x1, i32 0` and the compile fails inside llc ("expected value
        token"); --ir-target=spv fails too.  Integers pun correctly (icmp ne i32 %x, 0).  The design doc
        says any zero number puns as false, so the likely intent is `fcmp une x, 0.0` (NaN puns true, as
        in C) -- or, if floats should not pun, an analyzer refusal.  Either way a user never sees llc.
        The truthiness test is probably shared by if / when / unless / cond / and / or -- check them all.
        Repro: put_temp_files_here/bool-probe/07-float-pun.crisp (07-float-pun.temp.ll has the bad line).

[x] 165 `nil` IN RUNTIME CODE CRASHES THE COMPILER WITH AN SBCL TYPE ERROR, NOT A DIAGNOSTIC.
        FIXED 2026-12-08 (endeavour 219, overlay): runtime `nil` is `false` where a value is required -- an
        `if` condition (macro-made ones included) and a `let` init; a bare `t` that names no variable is
        refused with a message pointing to `true`.  NOT a global nil -> false: SBCL's (unless c x) is
        (if c nil (progn x)), whose nil is a void branch.  tests/spec/219-bool-and-not/05, errors/01.
        Found 2026-11-18 (bool audit):
            (def-function f (x) (declare #'(int => int)) (if nil 1 2))
        fails with "The value NIL is not of type SB-SYS:SYSTEM-AREA-POINTER" -- an internal error leaking
        out (NIL reached an LLVM binding as a value ref).  Plan agreed 2026-11-18: runtime `nil` is
        ACCEPTED as `false` (macros produce it: a CL-side `(if ,flag ..)` whose flag computed to NIL),
        alongside the new bool / true / false / not work; `T` stays refused (it is the template type
        name) with a message pointing to `true`.  Until then, at minimum a real diagnostic.
        Repro: put_temp_files_here/bool-probe/04-nil-runtime.crisp.

[ ] 166 TEMPLATED (gen-) AND MACRO-MADE KERNELS GET NO METADATA -- NOTHING TO HOIST, LIKELY NO API PARAM INFO.
        Found 2026-11-19 (template audit of ideal_001 gen-XXXX):  a templated def-kernel instantiated with
        (gen-cell_add int "cell_add_i") compiles (.entry cell_add_i / cell_add_f in the PTX) but its
        .metacrisp is EMPTY, so --hoist=cuda says "No kernels found ... Nothing to hoist."  A plain
        def-kernel in the same file gets its sidecar.  tests/spec/068-tensor-kernel-boundary/07 shows
        the same.  A defmacro expanding to (progn (def-kernel ..)) has the same failure.
        CAUSE (confirmed): extract-defined-kernels (src/metadata.lisp:337) lists kernels by scanning the
        TOP-LEVEL source forms for a literal (def-kernel ..); a kernel inside with-template-type / (<T>)
        or produced by a macro is invisible to it.  --single-pass takes the other branch,
        *compiled-kernels* (pushed by the def-kernel macro as each kernel really compiles), and there
        the same file yields A-hoist_cell_add_i/_f.metacrisp and two correct _CUDA.cu launchers.
        SCOPE: src/api.lisp:507 makes the same forms-or-*compiled-kernels* choice, so the C API /
        crisp_gpu very likely lose param info for these kernels too (by reading, not yet run).
        FIX OPTIONS (not chosen): (1) always *compiled-kernels* through %only-forward-kernels -- check
        the 058 multi-file specs for other files' kernels leaking in (the reason the forms scan exists,
        BUG 042); (2) forms scan + kernels compiled while THIS file was processed; (3) gen- registers
        its instantiations for the scan (misses macros).
        CROSS-FILE gen- (Chris, 2026-11-19; an undocumented, untested Crisp meme): the template and its
        instantiation may live in different files, chosen per device at the command line --
            A.crisp       (<T> (def-kernel A ..))
            A_fp16.crisp  (gen-A bfloat16 "A_kernel")      A_fp32.crisp  (gen-A float "A_kernel")
            crisp-compile someDev.crisp A.crisp A_fp16.crisp     (someDev = its def-hardware-profile)
        The fix must give A_kernel its sidecar in that layout (the kernel's "home" is the gen- file, not
        the def-kernel file), and the meme wants a 058-style spec plus a mention in ideal_001.
        NOTE (Chris, 2026-11-19): a multi-file compile is ONE translation unit -> one .ptx/.spv, so
        every kernel compiled in it IS in the output and deserves a sidecar.  That removes option (1)'s
        "other files' kernels leak in" worry and makes (1) the natural fix.  *compiled-kernels* is
        cleared by initialize-compiler (compiler.lisp:1860), which the API calls (api.lisp:575) -- not
        yet checked that it runs before EVERY API compile (BUG 162 is the warning).  No flag splits one
        compile into several outputs: main.lisp has none (--kernel-flag / --kernel-source only forward
        args to the hoister for --hoist-kernel=source), and --output-base (ideal_001 "Output Targeting
        Options", 📝) only NAMES the output.
        Repro: put_temp_files_here/tmpl-kernel-probe/A-hoist.crisp (default vs --single-pass),
        H-macro-kernel.crisp.

[ ] 167 A KERNEL TEMPLATED ON TWO TYPES FAILS WITH AN INTERNAL ERROR.
        Found 2026-11-19 (template audit):
            (with-template-type (T U) .. (def-kernel conv (A &out C) (declare #'((in-c T) &out (out-c U))) ..))
            (gen-conv int float "conv_i_f")
        fails: "The lists of keys and data are of unequal length." (a CL pairlis/mapcar error leaking out).
        The same (T U) on a def-function with (gen-conv int float) compiles.  Hypothesis: the kernel
        form of gen- (one extra trailing name string) miscounts type args vs template params when there
        is more than one.  Repro: put_temp_files_here/tmpl-kernel-probe/C-two-params.crisp (control:
        C2-two-params-fn.crisp).

[/] 168 HALF FIXED (234, overlay, pending fold; 2026-12-30: templated grid functions instantiate lazily; gen- with a kernel name still missing) -- gen- ON A def-grid-function IS NOT IMPLEMENTED, AND TEMPLATED GRID FUNCTIONS DO NOT WORK AT ALL.
        Found 2026-11-19 (template audit).  ideal_001 "kernels from `def-grid-function`" (marked ⚠️)
        promises: gen- on ANY grid function, templated or not, specializes it, and with a trailing name
        string also emits it as a standalone kernel.  None of it exists:
          - plain grid fn + (gen-zero-out "zero_out_k")            -> undefined function GEN-ZERO-OUT
          - templated grid fn + (gen-zero-out ulong "zero_out_ul")  -> undefined function GEN-ZERO-OUT
          - templated grid fn + (gen-zero-out ulong), no name        -> undefined function GEN-ZERO-OUT
          - templated grid fn called from a kernel, no gen-          -> "Unsupported form 'ZERO-OUT'"
        So with-template-type / (<T>) defines no gen- for a def-grid-function and does not register it for
        lazy instantiation either.  tests/spec/007-templates/01-templates.crisp:13 has a comment claiming
        "templated kernels and def-grid-function can be instantiated via gen-" -- no spec exercises the
        grid-function half.  DOC: that section should be 📝, not ⚠️, until implemented.
        CAUSE of the templated half (read 2026-11-19): with-template-type (src/templates.lisp:50) has
        cases ONLY for def-function, def-kernel / def-kernel-exact, def-struct / def-record and def-type;
        the cond has no fallback, so ANY other form in its body -- a def-grid-function included -- is
        SILENTLY DROPPED (hence "Unsupported form 'ZERO-OUT'": the function never existed).  The silent
        drop is a bug on its own: an unhandled form should be an error naming it.
        When implemented, the emitted kernel must get its sidecar (BUG 166 -- push it on
        *compiled-kernels*) and the cross-file layout of BUG 166 should hold for it too.
        Repro: put_temp_files_here/tmpl-kernel-probe/D-grid-templated.crisp, E-grid-plain.crisp,
        F-grid-templated-noname.crisp, F2-grid-templated-lazy.crisp.

[ ] 169 A RECORD HOLDING A STORAGE HANDLE IS ACCEPTED AS A STORAGE HANDLE ELEMENT -- NESTING SNEAKS PAST THE CHECK.
        Found 2026-11-27 (audit of ideal_001 "Storage Handle Type Definitions"):
            (def-record rec (a float) (data gv))          ; gv = (vector float :global :compact)
            (def-type rv (vector rec :align :compact :address-space :global))
            (def-kernel k (in &out out) (declare #'(rv &out gv)) (set! (~ out 0) (a~ (~ in 0))))
        compiles without a word.  The DIRECT form, (vector gv ..), is refused at the kernel boundary
        ("a storage handle whose element gv is itself a storage handle; storage handles cannot be
        nested") -- the record is a way around that check; the host would have to write device
        pointers into a buffer.  Struct-wrapped handles not yet probed (likely the same).
        NOT the bug: a vector of a SCALAR-only record works -- correct loads/stores, and REC's layout is
        in the .metacrisp -- so ideal_001's "an element cannot be a def-record" is stale.  Proposed rule
        (doc + check): an element type cannot be a Storage Handle, nor a struct / record that holds
        one (at any depth).
        Repro: put_temp_files_here/sh-typedef-probe/X4-record-with-handle-elem.crisp (refused control:
        X3-storage-elem.crisp; working scalar-record control: X2-record-elem.crisp).

[ ] 170 THE COMPILER ACCEPTS ANY make-scratch-XXXX SIZE KEYWORD -- UNKNOWN / MISSPELLED ONES FAIL ONLY AT HOIST.
        Found 2026-11-27 (audit of ideal_001 make-scratch-XXXX sizeExpression):
            (make-scratch-vector float :match-totl-thraeds :address-space :global)
        compiles rc=0 (PTX and SPIR-V) and the keyword is written verbatim into the .metacrisp
        (:size-expr match-totl-thraeds).  Only a hoister objects ("unknown symbolic :size-expr
        MATCH-TOTL-THRAEDS", rc=1 -- a good message, it lists the valid sizes).  Same for the
        doc-named but unimplemented :match-total-threads, :match-grid-size, :match-warp-size,
        :match-total-warps, and the record-only :match-warp-tile.
        The address-space rule lives only in the hoisters too: :match-num-workgroups and
        :match-global-size are global-only (sized at the launch anchor, 181/201) and refused on
        :local scratch only at hoist time.
        CONSEQUENCE: a C API / crisp_gpu user (no hoister runs) gets a symbol the runtime cannot
        resolve.  NOT verified what the API / Python layer then does with it.
        FIX: validate in the compiler at make-scratch-XXXX analysis -- known keyword set, and the
        local/global restriction -- with the hoisters' message text; the hoisters keep their checks
        as a backstop.  The known set should live in ONE place shared by compiler and both hoisters
        (hoist-cuda/main.lisp ~520-560, hoist-l0/main.lisp ~1615-1645), so adding :match-warp-size /
        :match-total-warps (TBD, per Chris) is one edit, not three.
        Repro: put_temp_files_here/size-expr-probe/typo.crisp, global-grid-size.crisp, and the
        local-* / global-* matrix in the same directory.

[/] 171 FIXED (234, overlay, pending fold; 2026-12-30) -- PTX: A FUNCTION OR KERNEL NAME WITH LISP PUNCTUATION (? ! * % < + ...) CRASHES llc -- OPAQUE ERROR.
        Found 2026-11-28 (audit of ideal_001 "First Order Functions"):
            (def-function is-even? (x) (declare #'(int => int)) ...)
        --ir-target=ptx: llc dies with "LLVM ERROR: Symbol name with unsupported characters"
        (exit 0xC000001D) while printing @"is_even?_int".  Crisp reports only "Tool invocation
        failed ... exited with error code 3221225501" -- nothing names the function or the character.
        Same for f!x, f*x, f%x, f<x, f+x (def-function) and for a KERNEL named k?.  --ir-target=spv
        accepts all of them (rc=0), so this is NVIDIA-only.
        CAUSE: LLVM names keep the Lisp spelling except - and ~ -> _ ; PTX identifiers allow only
        [A-Za-z0-9_$].  The rule is hand-copied in at least three places that must agree:
        %kernel-llvm-name (codegen.lisp:585), %lazy-variant-llvm-name (environment.lisp:186, its
        docstring says "kept in step by hand" with generate-function-prototype), and
        generate-function-prototype itself.
        FIX (to discuss): ONE name-mangling function used everywhere, mapping punctuation to an
        injective spelling (e.g. ? -> _p, ! -> _b ...) so is-even? and is-even cannot collide.
        KERNEL names are host-visible -- .metacrisp, both hoisters, the C API and crisp_gpu look the
        entry point up by name -- so the metacrisp must record the mangled entry name (or the
        lookups must apply the same function).  Not just cosmetic: Lisp authors WILL write even? /
        reset!.  Until fixed, at minimum a compile-time error naming the symbol.
        Repro: put_temp_files_here/fof-probe/B-sig-style-int.crisp (is-even?), p.crisp (f!x),
        kq.crisp (kernel k?); renamed control B-sig-style-int-noq.crisp compiles.

[ ] 172 UNKNOWN / MISSPELLED declare DIRECTIVES ARE SILENTLY IGNORED (def-function, def-kernel, let).
        Found 2026-11-28 (audit of ideal_001 "declare"):
            (def-kernel k (x &out out) (declare #'(int &out out-t) (max-register 8) (forward-onlyy)) ...)
        compiles rc=0 with no warning: the PTX has no .maxnreg (the budget the author asked for is
        gone), and the forward-only typo means --differentiate would try to differentiate the kernel.
        (bogus-directive 3) is equally accepted on a def-function, a def-kernel and in a let.  The
        doc-listed but unimplemented directives (inline, use, constexpr, register, single-task,
        entrypoint, kernel-name, warp-convergent, type-signature-of) are accepted the same way, so an
        author cannot tell "not implemented" from "worked".
        Only a LOOP body validates its declarations (unroll: anything else is an error) -- that is
        the model to follow.
        CAUSE: each consumer scans the declaration list for the names it knows (find/string-equal on
        the head, e.g. environment.lisp:62 UNIFORM, analysis/core.lisp:2218 OCCUPANCY-TARGET,
        control.lisp:2240 let UNIFORM); nothing owns the complete list, so nothing can reject the rest.
        FIX (to discuss): one registry of declaration names, each with where it is legal (function /
        kernel-only / let / loop / template); the analyzer errors on an unknown name (a "did you
        mean" for near misses is cheap) and on a known name in the wrong place (max-registers on a
        def-function, uniform on a non-let-bound name, ...).  Internal-only names the compiler injects
        itself (e.g. grid-function, entry-point) go in the registry too, flagged internal.
        Same family as BUG 170 (unknown scratch size keywords) -- accepting is not the language.
        KNOWN NAME, WRONG PLACE (added 2026-12-03): (local-size :set-to 128) (global-size :set-to 1024)
        on a def-function the kernel calls is silently ignored -- the kernel's .metacrisp has no sizes
        and the hoisted launch is 1x1x1.  ideal_001 once promised call-chain merging of these; Chris
        moved that to future-directions (likely drop), so they are KERNEL-ONLY and the registry should
        refuse them elsewhere.  Repro: put_temp_files_here/hoist-probe/sub.crisp.
        declaim TOO (added 2026-12-07, audit of ideal_001 "Static Analysis"): the only declaim is
        (declaim (precision fast|ieee)); %process-declaim (analysis/core.lisp:1241) ignores every other
        clause ON PURPOSE ("forward-compatible", says its docstring).  So the doc's (declaim
        (check-barriers)) and a misspelled (declaim (check-coalese)) both compile rc=0, silently.  The
        registry should cover declaim clauses as a fourth place (file level), and the docstring's
        forward-compatibility policy goes with it.  Repro: put_temp_files_here/sa-probe/d.crisp.
        Repro: put_temp_files_here/declare-probe/typo.crisp, let.crisp, f-*.crisp / k-*.crisp.

[x] 173 FIXED (endeavour 227, 2026-12-24) -- 3-D LAUNCHES LOSE THE Z DIMENSION IN BOTH HOISTERS (L0 drops local z; CUDA drops z entirely).
        FIX: both hoisters read the third :set-to element.  L0 (src/hoist-l0/main.lisp):
        zeKernelSetGroupSize gets local z; every z group count divides by local z (or the third
        :tile-shape extent); the geometry block emits wg_size_z only for a 3-D workgroup, so 1-D / 2-D
        host files are byte-identical.  CUDA (src/hoist-cuda/main.lisp): block z in the launch, gridZ from
        a third :set-to / :derive-from dim, block z in the :strided occupancy block size.  Hoist corpus
        (766 specs, L0 + CUDA): only 3-D kernels changed.  BMG metal: 227/01 222 222 444 3, 227/02
        64 33 18 3.  H100 metal (2026-12-24): the same values; 193/52 and all of 227 pass.  Not touched: the
        --hoist-kernel=source launch cross-check still compares two block axes.
        Found 2026-12-03 writing tests/spec/193-logging-output/52-when-thread-is-3d-metal.crisp:
            (global-size :set-to (4 4 4)) (local-size :set-to (2 2 2))
        L0   : zeKernelSetGroupSize(kernel, 2, 2, 1);  groupCount = { (4+1)/2, (4+1)/2, 4 }
               -> 2x2x1 workgroups in a 2x2x4 group grid.  The global extent survives (4x4x4) but the
               declared workgroup shape does not -- wrong for anything that sizes local scratch or
               relies on get-local-id 2 / the workgroup's z extent.
        CUDA : gridX,Y,Z = (4+1)/2, (4+1)/2, 1 ; block = 2, 2, 1  -> 4x4x1 threads: the whole z
               dimension is gone.  Spec 52 elects global (3,2,1), which does not exist there, so it
               MUST FAIL on NVIDIA metal (it SKIPs locally only for lack of nvcc).  Spec 52 now pins it.
        CAUSE (L0): %l0-emit-dispatch (hoist-l0/main.lisp:1116) computes local-x / local-y only and
        hard-codes 1 for z in zeKernelSetGroupSize; the group count passes the global z through
        unchanged.  CUDA: same shape in its dispatch emitter (hoist-cuda/main.lisp ~1895) -- not read
        line by line yet.
        Repro: tests/spec/193-logging-output/52-when-thread-is-3d-metal.crisp (--hoist=l0 / =cuda, read
        the launch lines in the generated .cpp / .cu).

[x] 174 FIXED (endeavour 227, 2026-12-24) -- A QUOTED :set-to LIST CRASHES BOTH HOISTERS ("The value QUOTE is not of type REAL").
        FIX: the compiler normalises it.  %227-unquote-set-to (overlay, for src/analysis/core.lisp) strips
        the quote from a global-size / local-size / num-groups :set-to as the declarations enter
        internal-def-function, so nothing downstream sees QUOTE.  Repro (193/51 quoted) now hoists for L0
        and CUDA; its L0 host code is identical to the unquoted spelling's.
        Found 2026-12-03:  (global-size :set-to '(16 8)) (local-size :set-to '(8 4))
        compiles (rc=0) -- tests/spec/109-tile-stride-hardware-stride/11-hw-workgroup-idx-2d.crisp uses
        this spelling and is green because it never hoists -- but --hoist=l0 and --hoist=cuda die with
        a raw SBCL type error and no source location.  The unquoted (16 8) hoists correctly.
        FIX (to discuss): pick ONE spelling.  Either the compiler normalises (quote (16 8)) to (16 8)
        before writing the .metacrisp, or it refuses the quote with a message naming the declaration.
        Either way the hoisters should never see a QUOTE.
        Repro: put_temp_files_here/wti/51-when-thread-is-2d-metal.crisp with the quote restored
        (sed "s/:set-to (/:set-to '(/").

[ ] 175 num-groups IS A SILENT ALIAS FOR global-size; ITS :max IS IGNORED.
        Found 2026-12-03 (audit of ideal_001 "Hoisting and Enqueing a Kernel"):
            (num-groups :set-to 8) (local-size :set-to 64)
        hoists to groupCount = { (8 + 63) / 64, 1, 1 } -- 8 THREADS in one group, not 8 groups.  Both
        hoisters take (or global-decl num-groups-decl) (hoist-l0/main.lisp:1140,
        hoist-cuda/main.lisp:1905, hoist/source-mode.lisp:211), so every num-groups key is read as if
        it were global-size.  (num-groups :max :local-size), the form ideal_001 documents, is accepted
        and does nothing: no :max is read anywhere in src.
        Tests do not see it: 089/06 checks metadata only; 089/14 is :strategy :strided, which sizes the
        grid from the hardware whichever declaration carries it.
        DECISION PENDING (Chris): make num-groups mean GROUPS (:set-to N -> N groups x local size;
        :max -> a min() clamp on the group count, :max :local-size the documented case) or drop it.
        Repro: put_temp_files_here/hoist-probe/ngonly.crisp, ngmax.crisp.

[ ] 176 (as-bits type val) -- THE ONLY BIT REINTERPRETATION -- IS UNREACHABLE FROM CRISP SOURCE.
        Found 2026-12-03 (audit of ideal_001 "Bit Twiddling" / "Hardware Bit Packing"):
            (def-kernel k (x &out out) (declare #'(float &out out-t)) (set! (~ out 0) (as-bits uint x)))
        fails: "Unsupported form 'AS-BITS' found in function body."
        CAUSE (read 2026-12-03): analysis/ops.lisp:1529 (def-expression-analyzer as-bits
        analyze-bitcast-expression) expands (types/registry.lisp:190) to a setf on the LITERAL symbol
        in an EQ table -- crisp.compiler::AS-BITS.  package.lisp neither exports it nor imports it into
        :crisp-language, so a user's as-bits reads as crisp-language::AS-BITS and misses.  The trap the
        comment at ops.lisp:1556 describes (register by name in BOTH packages, as the 175/185 ops do).
        The machinery behind it exists and is used internally: semantic-bitcast + its codegen
        (codegen.lisp ~2997), and endeavour 201's %lbs-to-bits / %lbs-from-bits build bitcasts.
        analyze-bitcast-expression itself is a stub: (error "Invalid type") for a non-symbol type, and
        it does no size check -- an i32 <-> i64 bitcast would reach LLVM and die there.
        WHY IT MATTERS FOR 1.0: with a working as-bits, users can write any of ideal_001's deferred
        hardware packers (half-2x16, double-2x32, ...) in a few lines; without it they cannot.
        FIX (to discuss): register by name in both packages; refuse a size mismatch (and non-scalar
        types) with a message; add a metal spec (float <-> uint round trip, half <-> ushort) and a
        writing-crisp.md / ideal_001 entry.  No spec or doc mentions as-bits today.
        Repro: put_temp_files_here/bits-probe/ab.crisp.

[ ] 177 SPIR-V: LOGGING (get-global-id) CAN CRASH llvm-spirv -- THE BUILTIN IS RE-LOADED AS <6 x i32>.
        Found 2026-12-07 (audit of ideal_001 "Logging and Debugging"), --ir-target=spv --logging-output:
            (r-t-output-0 "a" 1.5 (to-uchar 3) (get-global-id 0))
            (r-t-assert-0 (> (get-global-id 0) (to-ulong 100)) "b" (get-global-id 0))
        llvm-spirv aborts: "LLVM ERROR: Unsupported vector type with 6 elements" (in
        SPIRVLowerBitCastToNonStandardTypePass).  The user sees only "Tool invocation failed ... exited
        with error code 1".  PTX compiles the same kernel fine.
        OBSERVED: the optimized IR loads the builtin as
            %globalinvocationid1 = load <6 x i32>, ptr addrspace(1) @__spirv_BuiltInGlobalInvocationId
        then bitcasts to <3 x i64> and extractelements lo/hi words for the log packet (y3.opt.ll:161-173).
        The unoptimized .temp.ll has no <6 x ...>: opt folds the log's 64-bit lo/hi split back into the
        builtin load.  (Hypothesis, not verified: instcombine sees only i32 uses of the loaded value.)
        FRAGILE: each statement alone compiles; the same pair with three floats in place of the uchar
        compiles; two unguarded sites compile.  Only this mix has been seen to fail.
        RELATED: [[o3-strips-spirv-decorations]] -- a SPIR-V builtin global must survive opt intact.
        FIX (to discuss): split ulong log values in a way opt cannot fold into the builtin load (e.g. read
        the builtin through the existing scalar path, or freeze/volatile the value before the split), or
        legalise after opt.  Also: name the llvm-spirv failure in the error, not just the exit code.
        Repro: put_temp_files_here/strings-probe/y3.crisp (s3.crisp is the original).

[ ] 178 A STRING LITERAL OUTSIDE die / r-t-* / c-t-* / :msg FAILS WITH "Unsupported form '<the string>'".
        Found 2026-12-07 (audit of ideal_001 "Strings").  Crisp has no string type: a string is legal
        only as a literal argument to die, r-t-output(-0), r-t-assert(-0), c-t-output, c-t-assert and the
        hoisting :msg.  Anywhere else the error reads as if the compiler did not understand the text:
            (let ((s "bound string")) (r-t-output s ...))   => Unsupported form 'bound string' found in function body.
            (def-function msg () (declare #'(=> nil)) "from a function")  => Unsupported form 'from a function' ...
        FIX (to discuss): in the analyzer, a string literal in any other position says so: "Crisp has no
        string values; a string may appear only as a literal argument to die, r-t-output, r-t-assert,
        c-t-output, c-t-assert or a :msg".  Add an errors/ spec for the let-bound case.
        Repro: put_temp_files_here/strings-probe/s1.crisp, s2.crisp.

[ ] 179 THE CLI SILENTLY IGNORES UNKNOWN / MISSPELLED FLAGS AND UNKNOWN FLAG VALUES.
        Found 2026-12-07 (audit of ideal_001 "Compiler Invocation and Options").  All exit 0, no message:
            --outptu-dir=foo                          ignored (and --output-dir itself is not implemented)
            -DX=3                                     ignored (-D / def-parameter do not exist)
            --ir-target=bogus                         NOTHING is written -- not even an error
            --ir-target=ptx --ir-target-arch=sm_9O    the PTX says ".target sm_9o"; ptxas / the driver fail later
            --ir-target=spv --ir-target-arch=sm_90    an NVIDIA arch on SPIR-V is accepted
        CAUSE: main.lisp's argument parser (~line 120) splits args on a leading "-", then each consumer
        looks up only the flags it knows (member / %flag-value, main.lisp:71); nothing owns the full list.
        %parse-ir-target (main.lisp:85) interns any unknown value as a keyword; --ir-target-arch= is
        interned unchecked.  The Compile API already does it right: %api-parse-flags (api.lisp ~60)
        REJECTS unknown flags -- its docstring even notes "the CLI ignores them".
        FIX (to discuss): one table of CLI flags (name, takes-value, legal values or validator), shared
        with the API's tables where they overlap; unknown flag / unknown value -> error listing the
        legal ones (a "did you mean" is cheap); --ir-target-arch checked against the arch list for
        its --ir-target.  Internal flags (--serve, --kernel-source=, --kernel-flag=) go in the table
        flagged internal.  Same family as BUGs 170 / 172 -- accepting is not the language.
        Repro: any kernel, e.g. put_temp_files_here/sa-probe/d.crisp, with the flags above.

[ ] 180 --differentiate: A STRUCT BUILT IN A KERNEL AND PASSED TO A USER FUNCTION DIES "Unknown variable G_ON_ADJ".
        Found 2026-12-08 (endeavour 219, spec 06-bool-struct-field-metal; NOT bool-specific).
            (def-struct Gate (on int) (weight int))
            (def-function gated (g) (declare #'(Gate => int)) (if (on~ g) (weight~ g) 0))
            (def-kernel k (xs &out out) (declare #'(ivec-t &out ivec-t => nil))
              (let ((g (make-Gate :on 1 :weight 7))) (set! (~ out 0) (gated g))))
        compiles forward; under --differentiate it fails "Unknown variable G_ON_ADJ" (with two structs,
        G2_WEIGHT_ADJ).  Reading the field directly in the kernel, (weight~ g), differentiates fine -- the
        failure needs the call.  Reproduced with the ORIGINAL src definitions of
        %pre-register-differentiable-fns, %handle-single-value-backward, %active-scalar-vars and
        %strip-ctx-declares re-evaluated over 219's overlay, so it predates 219.
        LIKELY AREA (hypothesis, unverified): the record-param field-adjoint path
        (*record-param-field-adjs*, %handle-constructor-backward) expects per-field adjoint names for a
        struct ARGUMENT, but a kernel-local struct (not a kernel param) never had them bound.
        Repro: put_temp_files_here/219/ps-a.crisp.

[x] 181 A TEMPLATED def-type AT A KERNEL BOUNDARY: THE GENERATED LAUNCHER SETS UP NO KERNEL ARGUMENTS, SILENTLY.
        Found + FIXED 2026-12-09 (endeavour 220).  (<T A> (def-type my-vec (vector T :align A ..))) and a
        kernel declaring (my-vec float :compact): the IR was right, but --hoist=L0 wrote a launcher with no
        argument setup at all, which compiled and exited 0.  CAUSE: the .metacrisp wrote the unexpanded
        (my-vec float :compact) as the parameter's :type, and templated aliases never reached :aliases
        (serialize-aliases reads *crisp-type-aliases*; a templated def-type registers only in
        *crisp-template-aliases*).  Every metacrisp reader -- resolve-type-alias in the hoist, the Python
        API's %api-kernels-of-metacrisp -- resolves alias NAMES only, so the argument was skipped.
        FIX (decision (b)): a specialization at the kernel boundary gets an implicit name,
        MY-VEC_FLOAT_COMPACT, registered as a plain alias and written to :aliases; alias TARGETS are written
        fully expanded (a symbol target becomes a C++ typedef in the L0 hoist).  Specs 220/01, 07.

[x] 182 A STORAGE-HANDLE TYPE USED ONLY INLINE (OR VIA A TEMPLATE) NEVER GOT ITS ACCESSORS: zeKernelCreate FAILS.
        Found + FIXED 2026-12-09 (endeavour 220).  A kernel declaring (vector float :align :compact
        :address-space :global) inline, with no def-type of that type anywhere in the file, and using
        loop-vector-stride: the module IMPORTED length__tensor_float_1_global_compact_last without defining
        it, and the L0 launcher failed with ZE_RESULT_ERROR_INVALID_KERNEL_NAME (0x78000018).  CAUSE: a
        handle record's accessor functions are instantiated (compiled into the module) as a side effect of
        valid-type-p at TOP-LEVEL time, and only a def-type form triggered that.  Proven by adding an UNUSED
        plain def-type of the same type: the import became an export.  FIX: visit-toplevel-form runs
        valid-type-p on every storage-handle type a def-kernel (before it explodes its handles) or
        def-function declares -- the same call, at the same point, as def-type.  Spec 220/08.
[ ] 183 A def-struct (OR def-record) WITH A SMALL-VECTOR MEMBER (float4, float3 ...) CANNOT BE DEFINED.
        Found 2026-12-11 (endeavour 222, soa-vector; predates 222).  The design doc allows small vectors as
        struct members, and soa-vector (D6) relies on it.  Any struct or record with one fails to compile:
            (def-struct body (pos float4) (mass float))     ; or (vel float3); or def-record
        -> "Could not resolve all struct definitions. cycles or unknown types detected: (BODY BODY)".
        The same kernel with (px float) in place of the float4 compiles (control).
        MEASURED: get-native-size and get-native-base-alignment (structs.lisp) have no device-vector case:
        (get-native-size 'float4) -> "Unknown type for size: FLOAT4", and the same for alignment.
        register-struct-definition catches that error and defers the struct (*defer-struct-validation*);
        finalize-struct-definitions then reports the misleading "cycles or unknown types".  So there are two
        problems: the missing case, and the deferral swallowing the real error.
        NO spec anywhere has a struct with a small-vector member, so this path was never exercised.
        BEFORE FIXING, understand (open questions):
          - size / alignment of a 3-wide vector: LLVM's alloc size of <3 x float> is 16 (and view indexing
            strides by llvm-size-of), but the registry records float3 as 96 bits.  Which governs a struct
            member's offset?  (222's %soa-field-layout uses the LLVM alloc size: float3 = 16, half3 = 8.)
          - does compute-native-layout's offset agree with the LLVM struct type ensure-struct-llvm-type
            builds?  If LLVM pads <3 x float> to 16 and the native layout says 12, every later field moves.
          - the host side: the hoist's C struct and its float3 typedef must have the same layout.
          - records (compute-record-layout) and the struct-at-kernel-boundary / shadow-struct A|D paths.
        Repros: put_temp_files_here/222/bug183/{a-struct-float4, b-struct-float3, c-record-float4,
        d-struct-scalars-control}.crisp.  Blocked: 222's unit tests small-vector-members-accepted and
        layout-small-vectors (soa-vector-types.unit.lisp).

[ ] 184 THE L0 / CUDA LAUNCHERS SILENTLY SKIP A KERNEL PARAMETER WHOSE TYPE THEY DO NOT RECOGNISE.
        Found 2026-12-12 (endeavour 222, step 5).  generate-kernel-arguments-with-usm (src/hoist-l0/main.lisp)
        and its CUDA twin end in a COND with no fall-through arm: a soa-vector parameter (before 222 taught
        them) matched no branch, emitted nothing, and every LATER argument shifted down -- `out` landed in the
        soa-vector's PTR slot.  The C++ compiled; nothing named the problem.  Same family as BUG 181 (a
        templated def-type that set up no arguments, silently).  FIX (not done): an (t (error ...)) arm
        naming the parameter and its type -- check every branch first: today a param type that legitimately
        needs no argument would also land there.

[x] 185 A VIEW TYPE FIRST MET INSIDE A KERNEL BODY, BUILT WITH %marshall-tensor, NEVER GOT ITS ACCESSORS.
        Found + FIXED 2026-12-12 (endeavour 222, step 4).  BUG 182's sibling: (w~ sv) builds a
        (tensor float 1 :global :compact-offset :last) view with %marshall-tensor; then length~ of it was an
        IMPORT and zeKernelCreate failed 0x78000018 (ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).  CAUSE:
        %marshall-tensor -> %ensure-storage-struct-instantiated EVALs the template, which registers the
        accessors without compiling them; valid-type-p (182's fix) compiles them, but no one called it for
        a type that exists only in the body.  FIX (222 overlay): the soa member access calls
        valid-parameterized-type-p on the view type before %marshall-tensor expands.  Spec 222/07.
        Any OTHER new caller of %marshall-tensor with a body-only type would hit the same.

[x] 186 A STRUCT WHOSE NAME CONTAINS AN UNDERSCORE CANNOT BE THE ELEMENT OF A VECTOR / TENSOR / SOA-VECTOR.
        Found 2026-12-13 (endeavour 223, gap 1).  Forward compile, no --differentiate:
          (def-struct my_pt ..) + (vector my_pt ..) param, (x~ (~ v i))
              -> "No matching function overload found for 'X~' with argument types (MY)."
          (def-struct my_pt ..) + (soa-vector my_pt ..) param, (x~ s i)
              -> "No matching function overload found for 'X~' with argument types
                  (SOA-VECTOR_MY_PT_GLOBAL_COMPACT ULONG)."
        The same two kernels with the struct named `pt` compile (positive control).
        LIKELY CAUSE (hypothesis): unmangle-template-struct-name (src/mangling.lisp) splits the mangled
        name on EVERY #\_, so SOA-VECTOR_MY_PT_GLOBAL_COMPACT -> (SOA-VECTOR MY PT GLOBAL COMPACT): the
        struct name is cut and every later argument shifts.  ~18 callers (analysis, codegen, metadata,
        templates, type-checker, mma).
        WHY IT MATTERS NOW: the 101 shadow struct is always NAME_ADJ, and 223's E1 makes a soa-vector's
        gradient (soa-vector S_ADJ ..).  With 223's gap-1 overlay, 222/02-out-param-metadata under
        --differentiate compiles but the s_grad pointer slot of k_soa_out_grad's physical signature is
        (c-pointer :address-space ADJ) -- SILENTLY wrong; validate-222-soa-param-metadata catches it.
        Repros: put_temp_files_here/223/bug186/{us,vs}.crisp (fail), {uc,vc}.crisp (controls).
        FIXED 2026-12-13 (223 overlay, belongs in src/mangling.lisp): the cause above was right.
        mangle-template-struct-name now RECORDS each name's tokens (*186-mangled-name-tokens*); the
        unmangler uses them when present, else splits as before.  A param that is a registered type
        (MY_PT, SAMPLE_ADJ) is one token; a recorded mangled param (POINT_FLOAT) contributes its own
        tokens, so arity regrouping is unchanged.  NOT covered: the user-level NAME-TYPE helper macro
        (templates.lisp:171) formats its own name -- it still splits.
        PROOF: my_pt IR == pt IR byte for byte (vector and soa-vector).  IR corpus without/with the fix
        (1358 specs x 4 modes): 9172/9180 byte-identical, no exit code changed.  The 8 that differ are
        --differentiate outputs of struct-at-boundary specs (009/12, 056/01 03 04 05 07 08, 103/02) and
        show BUG 186 had been live in the 101 path all along: the shadow-struct gradient cell
        (cell POINT_ADJ) unmangled as (cell POINT ..), so the backward's set! into it emitted
        `load %POINT` from a cell holding %POINT_ADJ ({float,i32} vs {float,float} in 056/03).  All 10
        such loads are DEAD (only use is the def; the next instruction stores) -- no gradient changed;
        they are now `load %POINT_ADJ`.  Unit 392/392, E2E 1913/1913, negative 525/525.
        Regression spec: 223/03-underscore-struct-metal (on metal, L0).


[x] 187 A KERNEL PARAMETER NAMED <P>_GRAD (P ANOTHER PARAMETER) IS SILENTLY SHADOWED IN THE BACKWARD KERNEL.
        Found in 223 (02-grad-by-hand), but NOT soa-specific.  Repro (plain vectors):
            (def-kernel clash_ctl (a a_grad &out y) ... (set! (~ y i) (* (~ a i) (~ a_grad i))))
        Backward params: a a_grad y Y_GRAD &out A_GRAD A_GRAD_GRAD.  Crisp symbols are
        case-insensitive, so the INPUT a_grad and the generated gradient-of-a A_GRAD are the SAME
        name; the later binding wins.  PTX of clash_ctl_grad: the primal read of a_grad comes from
        param 24 (A_GRAD, the &out gradient buffer) instead of param 6 -- and a's atomic-add lands
        in that same buffer.  Compiles cleanly; gradient silently wrong.
        Same shape for an &out named <P>_GRAD (P an input): 223/02 had sv / &out sv_grad.
        CANDIDATE FIX (not yet agreed): refuse at --differentiate with a message naming both params
        ("parameter A_GRAD collides with the gradient of A; rename it").  Renaming the generated
        names instead would change the backward ABI every hoist/VERIFY-AUTODIFF caller relies on.
        Repro: put_temp_files_here/223/clash/c1.crisp.
        FIXED (223, agreed 2026-12-13): refused.  %187-refuse-grad-name-collisions, called at the top of
        %generate-backward-kernel-ast, errors when a parameter is spelled <P>_GRAD (case-insensitively)
        for another parameter P: "Cannot differentiate kernel clash_ctl: its parameter a_grad has the
        name the backward kernel gives the gradient of parameter a ... Rename a_grad."  Error spec
        223/errors/01 (FAIL-WITH[--differentiate]; the forward still compiles); positive control: the
        renamed kernel differentiates.  --differentiate corpus: 1358/1358 byte-identical -- no existing
        spec had the collision.


[x] 188 A FLOAT TENSOR INPUT OF A KERNEL WITH A DOUBLE OUTPUT GETS ITS GRADIENT FROM AN 8-BYTE f64 ATOMIC INTO A 4-BYTE FLOAT ARRAY.
        Found in 223 (222/09, soa members c/f), but NOT soa-specific.  Repro (plain vectors):
            (def-kernel vec_f_to_d (a &out out)   ; a (vector float), out (vector double)
              ... (set! (~ out i) (* 2.0d0 (to-double (~ a i)))))
        Under --differentiate the adjoint chain is double (124 C: %ad-any-output-double), A_GRAD is
        declared (vector float) -- and the backward's scatter is `atom.global.add.f64` at
        A_GRAD + 4*i.  Each add writes 8 bytes over a 4-byte element (clobbering the neighbour) and
        at odd i the address is not 8-aligned.  Compiles cleanly.
        124/06 (mixed precision) covers only a CELL input, whose grad write IS narrowed (fptrunc at
        the grad-cell store); the tensor atomic-add! path never narrows.
        CANDIDATE FIX (not yet agreed): narrow the value to the gradient element type where AD emits
        the atomic-add! (%handle-tilde-backward, and 223's soa member read), e.g.
        (atomic-add! (~ A_GRAD i) (to-float adj)) when A_GRAD's element is float.
        Repro: put_temp_files_here/223/g4/vd.crisp; soa: 222/09 (s09_grad.ptx).
        FIXED (223 overlay): %188-narrow-to-grad-elem wraps the adjoint in (to-float ..) when the
        chain is double and the gradient element is float -- in %handle-tilde-backward's two
        tensor-input atomics and in 223's soa member read (element type from S_ADJ).  PTX:
        cvt.rn.f32.f64 then atom.global.add.f32.  On metal (L0): 223/06 (plain vectors, odd index)
        8.0 and 222/09 (soa c/f/d) 1/1/1; with the narrowing disabled they read 2.25 and 1.875
        -- the bug's real effect.  Corpus (--differentiate, 1358): only 222/07 and 222/09 changed.


[x] 189 A SUB-FUNCTION WITH AN ACTIVE INTEGER PARAMETER, OR AN INTEGER RETURN, CANNOT BE CALLED FROM A FLOAT-CHAIN DIFFERENTIABLE KERNEL.
        Found in 223 (222/14's length-of), NOT soa-specific.  Three shapes (plain floats / vectors):
          (a) ACTIVE ulong PARAM:  (def-function scale-by (x n) #'(float ulong => float) (* x (to-float n)))
              called as (scale-by (~ a i) i)  ->  "Type mismatch! Expected FLOAT but inferred DOUBLE."
              SCALE-BY_GRAD returns n's adjoint as DOUBLE (%ad-scalar-adjoint-type of ulong), accumulated
              into the kernel's FLOAT adjoint of i.
          (b) ulong RETURN:  (def-function len-of (v) #'((vector float ..) => ulong) (length~ v)) called as
              (to-float (len-of a))  ->  "No matching function overload found for 'LEN-OF_GRAD' with
              argument types (TENSOR.. FLOAT TENSOR..)".  LEN-OF_GRAD declares T_GRAD0 DOUBLE (a ulong
              return's adjoint); the float-chain kernel passed a FLOAT adjoint.
          (c) the other direction: (a)'s SCALE-BY under a DOUBLE output -- the kernel's chain is double
              (124 C), SCALE-BY_GRAD's T_GRAD0 is FLOAT -> "No matching ... 'SCALE-BY_GRAD' (FLOAT ULONG DOUBLE)".
        Also, silently: a def-function companion whose own chain is double (a cell param's ulong slots)
        calling a float sub-function failed to generate and was unregistered -- 052/23, 052/27, 081/07,
        101/05, 101/06 each lost the kernel body's function-level _grad (unused, so nothing failed).
        FIXED (223): %emit-sub-fn-backward converts at the call boundary, reading the types from the
        companion's OWN signatures in *function-table* (%189-companion-boundary-kinds): each seed is
        passed at its T_GRAD<i> type ((to-double s) / (to-float s)), and a DOUBLE delta is narrowed with
        (to-float d) into a FLOAT caller adjoint (%189-caller-adj-double-p: chain type, or a kernel
        input's own type).  A FLOAT delta into a DOUBLE adjoint widens implicitly and is left alone.
        NOT from the *differentiable-functions* entry: it is keyed by NAME, so with overloads (001/03's
        int and long ADD-TWO) it describes only the last one registered -- a first try that stored the
        types there dropped 001/03's int ADD-THREE_GRAD.  A position the overloads disagree on converts
        nothing, as before.
        EVIDENCE: 223/09 (a), 10 (b), 11 (c) on L0 metal: analytical 2.0 / 1.0 / 3.0 = FD; all three
        fail to compile with the fix removed (positive control).  --differentiate corpus (1358 specs) vs
        before: 1352 byte-identical; the other 6 are the 5 recovered companions above (pure additions,
        one function each, no backward kernel changed) and 222/14, whose error moves on to the implicit
        template instantiation of SUM-XW.
        Repros: put_temp_files_here/223/g5/intact.crisp (a), vlen.crisp (b), intact-dbl.crisp (c).
[ ] 190 A TEMPLATED FUNCTION WITH A SOA-VECTOR PARAMETER, INSTANTIATED IMPLICITLY, IS CALLED WRONGLY BY THE BACKWARD KERNEL.
        Found in 223 (222/14's sum-xw).  (with-template-type (S) (def-function sum-xw (sv i)
        #'((soa-vector S ..) ulong => float) ..)) called from a kernel with a (soa-vector sample ..):
        the forward compile deduces S = sample and instantiates sum-xw, but under --differentiate the
        kernel's backward is built first, from the template's OPTIMISTIC pre-registration
        (%pre-register-differentiable-fns, with-template-type branch, src/analysis/core.lisp): every
        param counted as a scalar delta, no :tensor-param-indices.  So the call passes no sv_GRAD and
        binds two deltas -> "No matching function overload found for 'SUM-XW_GRAD' with argument types
        (SOA-VECTOR_SAMPLE_GLOBAL_COMPACT ULONG FLOAT)".  The branch's comment ("concrete instantiation
        will update the entry with accurate counts before the backward walk runs") does not hold here.
        WORKAROUND (documented in writing-crisp.md section 12): an explicit (gen-sum-xw sample).  223/07 is
        that shape and passes on metal; a probe copy of 222/14 with the gen passes on L0 (x 1.0, w 1.0 = FD).
        Compare: a template over (vector T ..) is not deduced at all, even forward -- gen- is required there.
        CANDIDATE FIX (deferred, agreed 2026-12-13): classify the template's params from their declared type
        forms (a soa-vector / vector / tensor / cell head -> a :tensor-param-indices entry; a concrete
        integer -> %active-scalar-param-set) instead of counting all of them.  222/14 keeps its
        SKIP-WITH[--differentiate] until then.
[x] 191 A HALF / BFLOAT16 MEMBER OF A SOA-VECTOR INPUT GETS ITS GRADIENT FROM A 4-BYTE f32 ATOMIC INTO A 2-BYTE ARRAY.
        Found in 223 (probe put_temp_files_here/223/h16/h1.crisp, b1.crisp; both compile cleanly).
        (def-struct hs (x float) (h half)), a (soa-vector hs ..) input: the gradient struct HS_ADJ keeps
        h as HALF (the 101 shadow struct promotes only integers; debug log "soa-vector of HS_ADJ: member
        H type HALF"), so sv_GRAD.h is a 2-byte array -- but the backward's scatter is
        atom.global.add.f32 at sv_GRAD.h + 2i (PTX: shl.b64 ..,1 then atom.global.add.f32): it writes
        4 bytes over two elements, misaligned at odd i.  Same for bfloat16.  BUG 188's shape on another
        path.  Not run on metal: the VERIFY-AUTODIFF soa grammar has no 16-bit members yet.
        Policy to follow: endeavour 163 path (a) -- "16-bit weights, 32-bit gradients": a 16-bit input's
        _GRAD accumulates in fp32 (BMG cannot load a half atomicrmw fadd; fp16 accumulation loses
        precision).  CANDIDATE FIX (not agreed): the soa gradient struct promotes half / bfloat16
        members to FLOAT, as it promotes ints.  Open question: whether the 101 shadow struct of a plain
        struct with a half field has the same hole.
        ANSWER: it did, louder -- a plain struct param with a half field REFUSED to differentiate ("Type
        mismatch! Expected HALF but inferred FLOAT"; probe put_temp_files_here/223/h16/p1.crisp).  One
        root cause: %adj-type-for-field (the 101 shadow member type) passed every float type through.
        FIXED 2026-12-13 (endeavour 223, agreed): %adj-type-for-field maps half / bfloat16 -> FLOAT
        (directly or as a brand's base), via 163's own %crisp-narrow-float-scalar-p.  Every S_ADJ --
        soa gradient view and plain-struct shadow alike -- now has a 4-byte float where S has a 16-bit
        float.  Evidence: PTX of h1/b1 -- the gradient's h/b array is 4-byte strided (shl.b64 ..,2)
        under the f32 atomic, the forward still loads b16 and widens; p1 compiles, PS_ADJ = {float,
        float}, b32 stores at +0/+4.  No SPIR-V 16-bit extension is declared (h1/b1 spv: only
        SPV_EXT_shader_atomic_float_add).  On metal (L0/BMG): 223/14 (half) and 223/15 (bfloat16),
        x 2.5 and h/b 3.0, both EXACTLY equal to FD.  Positive control (fix removed): both fail -- the
        runner refuses a 16-bit gradient member.  Corpus I vs H (--differentiate, 1358 specs): 1357
        identical, rc identical; 222/04 differs only in MIX_ADJ = {float, float, double} (was {half, i16,
        float, double}) and its dead h accessors.  Harness: the VERIFY-AUTODIFF soa grammar now writes
        half / bfloat16 members (binary16 / RNE bf16 bits) and finite-differences them; a gradient
        member must still be float / double.  NOT on metal: a plain struct with a half field (the
        struct= grammar assumes 4-byte fields).  The L0 host run of 14/15 is BUG 192.

[x] 192 FIXED (endeavour 225, step 0, 2026-12-17) -- THE HOST GENERATOR EMITS A 16-BIT FLOAT STRUCT MEMBER AS AN UNDEFINED C++ TYPE.
        Found in 223 (2026-12-13), forward only -- not A|D.  (def-struct hsample (x float) (h half)) used
        by a kernel: the L0 hoist's generate-cpp-structs (src/hoist-l0/main.lisp ~361) writes a scalar
        member's Crisp type NAME as the C++ type, so the struct is `half h;` -> "unknown type name
        'half'" (bfloat16 likewise).  crisp-type-to-cpp-type already maps half / bfloat16 -> uint16_t,
        but the struct emitter does not call it (src/hoist-cuda/main.lisp ~381 looks the same).  A
        uint16_t alone is not enough: the harness fills field arrays with 0 1 2 3 as INTEGERS, so a
        16-bit float member would hold the bit patterns 0..3 (subnormals) and HOIST-EXPECT would read
        nonsense; it needs the binary16 / bf16 encoding on fill and decoding on print.  Blocks the L0
        host run of 223/14 and 223/15 (their gradient checks run on metal regardless).
        FIXED: both hosts store a 16-bit member as uint16_t, and the shared helpers are emitted before
        the structs.  The fill constructor, the by-value setter and arrays encode; operator<< and the
        soa-vector print decode.  CUDA's soa-vector fill now encodes too: it wrote (uint16_t)_i.
        Specs: 225-fft/01-06.  223/14 and 223/15 now run on the L0 host.  A plain 16-bit buffer
        still prints its bits (186/01-02).  Detail: tests/spec/225-fft/fft.md, step 0.

[x] 193 FIXED (endeavour 224, folded into src/ 2026-12-16) -- A SOA-VECTOR MEMBER WRITE COMPILES ONLY WHEN THE MEMBER IS NAMED LIKE A VECTOR COMPONENT (x y z w ...).
        Found in 224 (2026-12-15), forward, not A|D, not template-specific.  (def-struct cpl (real float)
        (imag float)) and `(set! (real~ zs i) v)` into a soa-vector &out: "Struct accessor REAL~ expects
        exactly 1 argument (the struct), got 2" (put_temp_files_here/224/probe/p10.crisp).  Reads work.
        Traced: set!'s dispatch (src/analysis/structs.lisp ~740) takes the assignable-lvalue route only
        when the accessor is in *expression-analyzers*.  X~ and W~ are there -- as the small-vector
        component accessors (analyze-dvec-component-ref), nothing to do with structs -- so every 222 /
        223 write spec, all using members x and w, worked by coincidence.  REAL~ is not, so it falls to
        %analyze-set!-struct-accessor, the plain-struct setter, which wants one argument.
        Blocks 224/02.
        FIX (agreed, overlay, 224 build r3): set!'s %analyze-set!-call-accessor sub-case 2b' --
        (m~ sv i) on a soa-vector goes through %222-soa-member-access in :write mode
        (%224-soa-member-set-target).  224/02 passes on L0 metal; p10 compiles.  Folded into src/ 2026-12-16.

[ ] 194 A|D OF A CELL OF A STRUCT GAVE A WRONG GRADIENT, SILENTLY.  NOW REFUSED.
        Found in 224 (probe p8; 052/19 and 052/21 read in their backward IR).  A read of a whole
        cell-of-struct element, (~ c) -- including (x~ (~ c)) -- gave the struct ONE scalar adjoint:
        the members' adjoints were summed and stored, as one float, into the FIRST member of c_GRAD;
        the other members' gradients were never written.  It compiled, and 052/19 and /21 were
        compile-only checks, so nothing noticed.
        224 refuses it (%224-refuse-whole-struct-element-access, "is a cell of a struct, and A|D does
        not differentiate a cell of a struct yet"); 052/19, 052/21 and 224/errors/02 expect that.
        FIX (not done): give a cell of a struct the member treatment a vector of structs has (224):
        (m~ (~ c)) as a member read with a per-member atomic into c_GRAD -- a cell member view, as
        (m~ v) is a strided vector view.

[ ] 195 A HANDLE TYPE FIRST MET IN A BACKWARD KERNEL'S MARSHALL IS REGISTERED WITHOUT ITS IR.
        Found in 224 (a vector of COMPLEX_FLOAT_ADJ, the gradient of a vector of complex).
        %ensure-storage-struct-instantiated (called by %marshall-tensor during the backward's pass-1
        scan) EVALs the tensor instance: it is registered in *crisp-structs* but its accessor
        functions are never compiled into the module, and every later request finds it "already
        instantiated".  The module then DECLARES parent__tensor_..._adj / length__... without defining
        them: L0 zeKernelCreate fails with 0x78000018 (ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).
        Any other handle type seen first in a backward kernel would do the same; float tensors escape
        because the forward kernel instantiated them first.
        Worked around for the AoS gradient type (224: %224-aos-adjoint-type instantiates it through
        valid-parameterized-type-p, into the module, where it is made).  General fix (not done): make
        %ensure-storage-struct-instantiated compile into the module when there is one, as
        %instantiate-template-if-needed does.

[x] 196 FIXED (endeavour 224, folded into src/ 2026-12-16) -- A TEMPLATE STRUCT INSTANCE USED ONLY AS A VECTOR'S ELEMENT TYPE IS NEVER INSTANTIATED.
        Found in 224 (probe p11).  (vector (complex float) ..) as a parameter, with no gen-complex and
        no read of an element, then (set! (real~ (~ zs i)) x): "Unknown struct type '(COMPLEX FLOAT)'
        during member lookup".  The TENSOR template auto-specializes for ((COMPLEX FLOAT) 1 ..) and
        mangling records the token, but COMPLEX itself is not instantiated, so valid-type-p says T and
        nothing is registered.  A soa-vector parameter of the same instance does instantiate it.
        With a (gen-complex float) it works.
        FIX (224, overlay): a def-kernel's declared types (%validate-kernel-parameters -- the kernel is
        exploded before register-function-signature sees it) and a def-function's
        (register-function-signature) instantiate every template struct instance they name
        (%224-instantiate-signature-structs).  Folded into src/ 2026-12-16.

[x] 197 FIXED (endeavour 224, folded into src/ 2026-12-16) -- A UNARY MINUS, (- a), DIFFERENTIATED WITH THE WRONG SIGN.
        Found in 224 (a complex-neg inlined by the scalarizer); general.  %handle-math-and-trig-backward's
        rule for - read (- a) as the binary (- a b) with b = NIL -- and NIL is a SYMBOL -- so a got +adj
        and a phantom nil_adj (declared, never read) got -adj.  (* 3.0 (- x)) differentiated to +3.
        No spec differentiated a unary minus on metal.  FIX (224, overlay): its own rule, d/da = -1;
        (+ a) and (- a b) no longer mint nil_adj.  224/12 passes VERIFY-AUTODIFF (-3).  Folded into src/ 2026-12-16.

[x] 198 FIXED (endeavour 224, folded into src/ 2026-12-16) -- MATH CODEGEN (sin cos exp log log2 tan asin acos atan pow atan2) DIES WHEN ITS OPERAND IS A CALL.
        Found in 224 ((exp (real~ z)), (atan2 (imag~ z) (real~ z))).  def-unary-math-codegen and
        def-binary-math-codegen look the operand type up with (gethash type *crisp-types*); a CALL's
        type is its return-type LIST, (FLOAT), so the lookup was NIL: "NIL is not of type CRISP-TYPE".
        sqrt and abs (another path) were fine; so was (exp x) of a variable.  FIX (224, overlay): the
        methods redefined through %224-def-unary-math-codegen / %224-def-binary-math-codegen with a
        by-name lookup that unwraps a one-element list (%224-crisp-type-by-name).  To fold: change the
        two src macros.

[x] 199 FIXED (endeavour 224, folded into src/ 2026-12-16) -- A TEMPLATE STRUCT CONSTRUCTED INSIDE A FUNCTION CALLS A CONSTRUCTOR WRAPPER THAT IS NEVER COMPILED.
        Found in 224 (make-complex in the prelude's conjugate, complex-mul, ...).  (make-S :a .. :b ..)
        for a template instance resolves to MAKE-S_T_WRAPPER, and both template instantiation paths
        (%instantiate-template-if-needed, ensure-template-instantiation) EVAL every _WRAPPER and never
        compile it -- right when it has compile-time fields (a type-spec maps to void), wrong when it
        has none: the module declared make_complex_float_wrapper_float_float and never defined it, and
        L0 refused the module (ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).  Compile-only specs never
        noticed (a declaration still "compiles").  FIX (224, overlay): skip only a wrapper with a :c-t
        parameter (%224-wrapper-has-ct-params-p).  Folded into src/ 2026-12-16.

[x] 200 FIXED (endeavour 224, folded into src/ 2026-12-16) -- A STRUCT PASSED BY VALUE TO A SUB-FUNCTION GOT A ZERO GRADIENT.
        Found in 224 (probe p15; endeavour 101's path).  The companion returns one delta per float leaf
        of a struct argument ({float, float} for a complex), but %emit-sub-fn-backward knew only RECORD
        arguments' per-field adjoints: it bound the deltas, added ONE to a scalar <arg>_adj that nothing
        read, and z_GRAD was assembled from z_real_adj / z_imag_adj, still 0.  No spec checked a struct
        argument's gradient on metal.  FIX (224, overlay): an argument with a struct shadow
        (*struct-kernel-param-shadows*) gets its deltas in declaration order (%224-shadow-leaf-adjs).
        224/20 passes VERIFY-AUTODIFF (6, 3).  Folded into src/ 2026-12-16.
        Still open: a TEMPLATE function with a struct parameter is pre-registered with one delta per
        parameter (BUG 190's mechanism), so the count is short; 224 inlines templates under
        --differentiate (the scalarizer), which sidesteps it for complex.

[x] 201 FIXED (endeavour 224, folded into src/ 2026-12-16) -- ON PTX A FUNCTION RETURNING A STRUCT IS NEVER DEFINED -- THE PTX CANNOT LINK.
        Found 2026-12-16 (224, checking that complex costs nothing).  generate-function-prototype
        (src/codegen.lisp, since 12516c86, 2026-01-17) returns early on PTX when the return type is a
        :struct or :record: "Skipping generation of function ~a on PTX due to struct return value
        (unsupported)", a log:warn.  The CALL is still emitted, so the module declares the function and
        never defines it; the compile exits 0.  ptxas: "fatal: Unresolved extern function
        'complex_mul_complex_float_complex_float'".  So on NVIDIA every kernel calling one is unloadable:
        pt-swap (#'(pt => pt)), make-S wrappers, and in 224 conjugate, complex-add/-sub/-mul/-div/-neg,
        the -scalar operators, complex-exp/-log/-sqrt/-sin/-cos -- every 224 operator spec (09, 13-19,
        21).  Unnoticed: no PTX spec ran such a kernel on a driver, and 224's CUDA check compiled only
        the host C++.  PROBE (put_temp_files_here/224/free/noskip.lisp, the skip removed): p_plain,
        a_op, 224/14, 224/21 all define their functions and pass ptxas -arch=sm_90a (CUDA 12.8); the
        a_op entry inlines complex-mul to 29 instructions, the hand-written interleaved-float kernel's
        count.
        FIX (224, overlay, 2026-12-16): generate-function-prototype no longer returns early; the PTX
        check stays as a log:debug.  Records too (010/05's simple-sky, record-returning, was dropped
        before; now defined, ptxas OK).  All 24 224 PTX modules pass ptxas sm_90a (the transcendental
        ones need libdevice now that their bodies are generated).  IR corpus r12 -> r14: no output
        changed (no corpus PTX job calls a struct-returning function -- why this lived 11 months).
        ON METAL: NVIDIA RTX A4000 (sm_86, PTX JIT), the CUDA hoist of every 224 spec, 22/22 HOIST-EXPECT
        (put_temp_files_here/224/metal/).  Folded into src/ 2026-12-16.

[x] 202 FIXED (endeavour 225, step 0, 2026-12-17) -- VERIFY-AUTODIFF CANNOT DRIVE A 16-BIT FLOAT STRUCT MEMBER IN AN OUTPUT OR A BY-VALUE STRUCT.
        Found in 225 step 0 (2026-12-17).  Test harness (tests/verify-autodiff-runner.lisp), not the
        compiler.  Two gaps:
        (a) %vad-output-soa-info refuses a :half / :bfloat16 member of an output-soa / output-aos
            ("float and integer members only"), and %vad-soa-sum reads floats only.  Hits 225/02 and
            225/06.
        (b) the struct-by-value binder knows :float and :int32 only.  A half member is written as
            a 4-byte float, so the kernel reads h = 0 (225/03: analytical s.x = 0, and FD s.h =
            1.17e7).  The gradient bytes the kernel wrote are right (h_ADJ = 3.0).
        The f16 / bf16 encoders already exist in the runner (BUG 191).
        FIXED: (a) 16-bit output members are summed decoded (:sum-types), each member array at its own
        step (:sum-steps -- a soa-vector half array is 2 bytes apart, which was 225/06's last failure).
        (b) the spec runner reads the by-value struct's members from the backward metacrisp
        (%vad-read-struct-members); %vad-finalize-struct-desc packs each field at its real offset and
        type, and reads its gradient by member index.  Specs: 225/02, 03, 06 pass on L0; the regression
        (056, 103, 223, 224, 225 under --differentiate) is all green.

[x] 203 FIXED (endeavour 225, step 2; folded 2026-12-19) -- A|D OF A MEMBER ACCESS ON AN AoS SCRATCH TILE (make-scratch-vector OF A STRUCT) IS REFUSED.
        Found in 225 step 1 (2026-12-17).  (make-scratch-vector sample 4) with (x~ tile i) / (w~ tile i):
        under --differentiate "Function W~ is not differentiable".  The forward is fine.  The same
        kernel on a make-scratch-soa-vector tile differentiates (223's per-member split,
        %223-canonicalize-scratch-soa-vectors), and a global vector of structs differentiates (224).
        Any struct, any member names.  fft!'s gradients need it (225 D8: the operand is AoS or SoA).
        Spec: 225-fft/24-scratch-aos-struct-grad-metal.
        FIXED (overlay): %223-scratch-soa-ctor-parts also accepts (make-scratch-vector S n) for a struct
        S, so 223's per-member split -- scratch is private, the backward kernel may lay it out as it
        likes -- serves an AoS tile too.  Two more pieces: the metacrisp's :structs now lists a
        struct used only as a scratch tile's element (collect-kernel-dependencies walks the implicit
        params' element types), and the VERIFY-AUTODIFF runner sizes such a tile from it
        (%vad-struct-bytes-from-forms).  24 passes on L0: analytical 3.0, numerical 2.9993.

[x] 204 FIXED (endeavour 225, step 2; folded 2026-12-19) -- A SCRATCH SOA-VECTOR OF A TEMPLATE STRUCT ((complex float)) FAILS ON THE HOST AND UNDER A|D.
        Found in 225 step 1 (2026-12-17).  (make-scratch-soa-vector (complex float) 4):
        (a) the forward compiles, but the hoist / metadata stops with "soa-vector layout: no struct
            named (complex float)" -- the layout is looked up by a struct NAME and a template
            instance is a list;
        (b) under --differentiate, "Function IMAG~ is not differentiable", while a hand-written
            (def-struct cpl (real float) (imag float)) in the same tile differentiates.
        Spec: 225-fft/25-scratch-soa-complex-grad-metal (and 15-fft-soa-tile-metal, once fft! exists).
        FIXED (overlay): (a) is BUG 206(b) -- the template is instantiated at the tile; (b)
        %223-scratch-soa-ctor-parts resolves a template element to its instance struct
        (%225-scratch-struct-name), so the per-member split applies.  25 passes on L0: analytical 3.0,
        numerical 2.9993.

[x] 205 FIXED (endeavour 225, step 2; folded 2026-12-19) -- A DOUBLE LITERAL CARRIED FLOAT PRECISION.
        Found in 225 step 2 (2026-12-17).  `6.283185307179586d` compiled to 0d401921FB60000000 (2 pi
        rounded to float, widened), `0.1d` to 0d3FB99999A0000000.  %try-parse-typed-literal strips
        the D and READs the digits with *read-default-float-format* = single-float.  Every Crisp
        double literal since the typed-literal parser has had float precision.  FIX (overlay): the
        digits of a D literal are read as a double; 0.1d is now 0d3FB999999999999A.  A literal with
        no suffix is still read as a float (writing-crisp: 1.0 is float), so it carries float
        precision even where it meets a double operand.

[x] 206 FIXED (endeavour 225, step 2; folded 2026-12-19) -- A TEMPLATE STRUCT'S FIRST USE, OTHER THAN AS A PARAMETER TYPE, FAILS.
        Found in 225 step 2 (2026-12-17).  Pre-existing since 224: every 224 spec had a (complex float)
        parameter, which instantiates the template first.  Without one:
        (a) (make-complex :real a :imag b) -> "Unsupported form 'MAKE-COMPLEX%DISPATCH'": the
            dispatch name has overloads only once an instance exists, and analyze-expression's call
            cases never reached the type checker's on-demand instantiation;
        (b) (make-scratch-vector (complex float) n) then (real~ tile i) -> "Struct accessor REAL~
            expects exactly 1 argument": the scratch analyzers never instantiated the element type
            (it is what made BUG 204's host error, "soa-vector layout: no struct named (complex
            float)").
        FIX (overlay): (a) analyze-incomplete-type-accessor, the hook every call form passes, sends
        an uninstantiated MAKE-X%DISPATCH to analyze-function-call; (b) analyze-scratch-tensor-expression
        and %check-soa-vector-element instantiate a template element first
        (%225-ensure-template-struct-instantiated).

[ ] 207 ON THE BMG, A FUNCTION RETURNING A STRUCT CHOSEN BY A NESTED IF RETURNS WRONG VALUES.
        Found in 225 step 2 (2026-12-17), forward, SPIR-V on L0.  The prelude's first twiddle ended in
            (if (= q 0) (make-complex ..) (if (= q 1) (make-complex ..) ...))
        as its return.  With a RUNTIME argument, (twiddle 0.125) gave (0, 0.707) instead of
        (0.707, -0.707), and (twiddle 0.25) gave (0, 1) instead of (0, -1); constant arguments,
        folded at compile time, were right.  The optimized LLVM IR is CORRECT: a switch on q, phis
        of the chosen floats, one insertvalue pair, ret.  The same function choosing the two
        members as scalars and building the complex once is right on metal, and so is the same
        struct-valued if inline in a kernel.  Suspect llvm-spirv or IGC with an aggregate return
        after that CFG; not investigated further.  Workaround in src/prelude/fft.crisp (scalar
        selects).  Probe kernels: put_temp_files_here/225/step2/tpl/ (twv.crisp, its .opt.ll).

[x] 208 FIXED (225, 2026-12-18; folded 2026-12-19) -- UNDER --differentiate, A KERNEL WITH NO (complex T) PARAMETER CANNOT CALL A COMPLEX TEMPLATE FUNCTION.
        Found in 225 step 2 (2026-12-17).  The 224 scalarizer (%224-scalarize-struct-values) takes
        its struct family and T from the kernel's PARAMETERS and runs only when one is a struct
        instance.  A kernel whose complex values are all local -- (twiddle f), (cis x),
        (make-complex ..), a scratch tile -- is not scalarized, so a call to a complex template
        function reaches the backward walk as an unknown function: "Function TWIDDLE is not
        differentiable".  Member accesses on a complex scratch tile alone are fine (225/25).  Every
        fft! gradient spec takes a (complex float) parameter, so this does not block fft!.  Spec:
        225-fft/09 (SKIP-WITH[--differentiate] names this bug).
        FIX (overlay, src/autodiff.lisp; tests/spec/225-fft/fft.md "2026-12-18 (evening)"): four gaps, each confirmed by
        a probe.  (1) The scalarizer ran only with a struct PARAMETER -- now also when the body builds struct
        values (%208-sc-body-families).  (2) (hi lo (fft-butterfly ..)) was scalarized as a call to HI -- now
        projected value by value (%208-sc-proj-nth).  (3) An operator on make-complex locals found no family --
        the body's families join the parameters'.  (4) T: read from literal arguments ((twiddle 0.25): float,
        %208-sc-bind-tparams) and carried on the result's instance; the prelude's (as T 0.5) / (as T 0.0) in
        complex sqrt / sin / cos became plain literals (exact; corpus: forward byte-identical, the 224/17-19
        backward kernels identical after O3).  New spec 225/33: VERIFY-AUTODIFF -1.9498253 vs -1.949825 by
        hand.  09's skip is gone; 10's was stale (it compiles with the scalarizer off -- uint output).
        STILL OPEN: a USER template whose body names T, on a complex local built from variables, gives up,
        and the error still says "Function X is not differentiable" (writing-crisp section 17).

[x] 209 FIXED (endeavour 225, step 3; folded 2026-12-19) -- A SCRATCH TILE WRITTEN BY A STATEMENT AND READ NONLINEARLY GETS A SILENTLY WRONG GRADIENT.
        Found in 225 step 3 (2026-12-17).  Pre-existing, not FFT-specific:
            (set! (~ tile i) (~ a i)) (sync-workgroup) (set! (~ out i) (* (~ tile (- 3ul i)) (~ tile i)))
        VERIFY-AUTODIFF: analytical 0.0, numerical 6.0005 (put_temp_files_here/225/zz-nl.crisp).  The
        backward kernel replays the forward's BINDINGS -- here the two tile reads, %ANF-T-3 and
        %ANF-T-4 -- but not its STATEMENTS, so the set! that filled TILE never runs there and the
        replayed reads see an empty tile.  The adjoint scatter / consume half is right; only the
        PRIMAL values the backward needs are missing.  A linear use of the tile (223/08, 225/21,
        225/24-25) needs no primal and is right, which is why it went unseen.  It is silent, where
        BUG 037 meant an unrecoverable primal to be a hard error.
        Blocks 225/18-20 (|X|^2 after fft!: analytical 0, numerical 48 / 0.75 / 6) and any FNO-style
        gradient with respect to weights applied to an fft! result.
        CAUSE (exact): Endeavour 149 refills such a tile, but only on a REQUEST, and requests were raised
        only by %ad-check-unresolved-primals inside %gfw-process-let -- a NESTED let's reads.  A read at
        the kernel's TOP level was never checked: no request, no replay, no refusal.
        FIX (overlay): %gbw-assemble-backward plans the top-level replay (%225-plan-top-level-replay:
        149's slice and safety check over the top-level sequence), and %ad-assemble-primal-replay
        splices each fill statement into the primal replay LET right after the binding that preceded
        it in the forward (BUG 100's mechanism; its core now emits a GROUP of statements per binding).
        %ad-replay-fill-targets counts fft! / %225-fft-planar! as filling their tiles.  Spec:
        225-fft/27 (analytical 6.0, numerical 6.0005); 225/18-20 pass with the exact hand values.

[x] 210 FIXED (225; folded 2026-12-19) -- ON THE BMG, fft! FUSED AT RADIX 8 GIVES WRONG BINS FOR N = 64 WITH 128 OR 256 THREADS.  (ROOT CAUSE: BARRIER NOT convergent)
        Found in 225 step 3 (2026-12-17).  fft! fuses radix-2 stages in registers (%225-fft-expansion):
        a radix-8 group loads 8 elements base + 8m, runs 3 stages, writes them back.  N = 64 is two
        radix-8 stages.  With (local-size :set-to 256) or 128, bins 0..15 are right and 16..63 wrong --
        exactly the m = 0, 1 slots of the last stage right and m = 2..7 wrong, a pattern WITHIN a
        thread's register group.  Deterministic.  The SAME expansion is right with W = 64, right
        for N = 512 / 2048 at W = 256 (more groups, more active threads), and right at radix 4.
        225/14 (N = 64, W = 32, three tiles, fft! / ifft! pairs) fails the same way.  Only W changes
        between a right and a wrong run, which points below Crisp (IGC register allocation / spills
        at a larger SIMD width?) -- the BUG 207 family.  Not proven.
        WORKAROUND: *225-fft-max-radix* = 4 (all specs pass).  NEXT: the same PTX on CUDA (225's pod
        run) at radix 8; the A/B switch is *225-fft-max-radix*.  Probe kernels:
        put_temp_files_here/225/sz/zz-sz-0064.crisp (the bit-map variant is in s3-bits).
        UPDATE (same day, more measurements):
        - NOT radix-specific.  At radix 4, N = 32 fails instead (W = 256); and 225/28 -- eight tiles,
          N = 2 .. 2048, one kernel -- fails even at RADIX 2 (2765 of 2810 bins), though each of its
          tiles alone is right at radix 2.  Bisect: 3 tiles right, 4 wrong (only the N = 32 tile).
        - CUDA (RTX A4000, sm_86): 37 / 37 right -- the radix-2 batch, the radix-4 and radix-8
          variants of every BMG failure, and 225/28.  THE EXPANSION IS CORRECT.
        - LLVM optimization level of the SPIR-V path: 225/28 is RIGHT with default<O0>, wrong with O1,
          O2 and O3 (+spv-opt-pipeline+).  So a pass already in O1 produces IR the BMG then runs wrong
          (CUDA runs its optimized PTX right).  Same family as BUG 120 / 207: right IR, wrong on the
          BMG.  Which O1 pass is not yet known.
        - The live default is radix 2 (*225-fft-max-radix*), which does not by itself avoid it (28).
        UPDATE 2026-12-18 -- ROOT CAUSE FOUND.  IT IS OURS, NOT IGC'S: __spirv_ControlBarrier IS
        DECLARED WITHOUT THE convergent ATTRIBUTE.
        - Bisect (LLVM -opt-bisect-limit, handed to libLLVM in-process via LLVMParseCommandLineOptions
          by an env-gated overlay probe): of O1's 2948 pass runs, 225/28 is right through 308 and
          wrong from 309 = SimplifyCFGPass on the kernel fft_sizes.
        - What 309 does: a tile with fewer butterflies than threads expands to
              if (tid < 4) {A};  barrier;  if (tid < 4) {B};  barrier
          SimplifyCFG sees the second branch test the same value and threads A straight into B,
          DUPLICATING the barrier onto the other path (block ifcont6961.critedge).  Lanes tid < 4
          now pass one barrier, the others a different one.  SPIR-V: a Workgroup ControlBarrier is
          undefined unless every invocation executes the same dynamic instance.  NVIDIA's bar.sync
          counts arrivals per barrier id, so CUDA runs it right.  The kernel's barrier count goes
          62 -> 73 after pass 309, 62 -> 90 after full O3.
        - LLVM may do this only because the call is not convergent (NVPTX's llvm.nvvm.barrier0 is
          convergent as an intrinsic).  The declaration is built in src/codegen.lisp
          %gen-spirv-control-barrier / %gen-spirv-warp-barrier with no attributes; nothing in the
          compiler emits convergent anywhere.
        - PROOF: the probe adds convergent to the declaration in the pre-opt .ll (mode 1), or to
          every function (mode 2).  Either way, full O3: barrier count 62 -> 62, and 225/28 bad 0.
          Radix 4: 34/36 -> 35/36; radix 8: 33/36 -> 35/36 (the one left is 22, step 4).  Controls
          without it reproduce 28 (and 14 at radix 8).
        - Reach: any SPIR-V kernel whose barriers sit between two branches on the same condition,
          and any other collective (subgroup shuffles / ballots, cooperative-matrix ops, split
          barriers) is equally unprotected.  On PTX the intrinsics are safe but the .sync.aligned
          inline asm (wgmma, tcgen05.ld, stmatrix, bar.warp.sync) carries no convergent either.
          BUGs 120 / 146 / 207 have no barriers -- not explained by this.
        - FIX: proposed, not applied (see 225 fft.md).  Probes (env-gated, inert without the env
          vars): CRISP_SPV_PASSES, CRISP_OPT_BISECT_LIMIT, CRISP_SPV_KEEP_DIR, CRISP_SPV_CONVERGENT,
          CRISP_FFT_MAX_RADIX; the last 'PROBE (temporary) -- BUG 210' blocks of the compiler overlay.
          Bisect logs: put_temp_files_here/225/bisect/.
        - SIDE FINDING: __crisp_const_table_* names hash LLVM constant ADDRESSES, so they differ
          from run to run (two compiles of 28 named the same table differently).  Harmless for
          dedupe, but not reproducible output; hash the values instead.
        FIXED 2026-12-18 (Chris: benchmark the narrow fix and Clang's model on the BMG; keep the full one
        unless it costs).  THE NARROW FIX IS LIVE: %gen-spirv-control-barrier / %gen-spirv-warp-barrier
        declare __spirv_ControlBarrier convergent (%mark-function-convergent).
        - Benchmarks (BMG, Docker, all matmul chapters + the reduction suite, three runs; put_temp_files_here/
          210-bench/findings.md, cmp-all.txt).  Code identity first (optdiff.lisp: O3 of every Intel
          benchmark kernel with and without the attribute): narrow changes 4 of 82 kernels, the SLM-tree
          reductions -- which had BUG 210 too (8 barriers duplicated to 15).  Timing: Crisp geomean 1.005
          vs peers 1.002 (noise); step1_slm_tree 7-10% FASTER; every matmul kernel byte-identical.
        - Clang's model (every definition, every collective declaration -- __spirv_Group* / Subgroup* /
          CooperativeMatrix* / ControlBarrier* / OpenCL work-group copies -- and every inline-asm call
          convergent): changes 30 of 82 SPIR-V kernels.  bf16 / fp16 top kernels 3-15% faster, but int8
          top 6-49% SLOWER and its variants 1.07-2.4x slower.  REJECTED (reverted).  On PTX it changed
          NOTHING: 36 NVIDIA benchmark kernels byte-identical (one fresh process per compile).
        - Spec 225/29 (no fft!): two branches on the same condition around a barrier.  Fails on the BMG
          with the fix switched off (bad 159), passes with it.  28 likewise (2765 -> 0).
        - Corpus vs after-225s3b: 288 jobs changed, all but 32 only by the attribute group; the 32 are 225
          (intended) and 111 / 113 / 158 SPIR-V kernels that LOST duplicated barriers (158 grad: 10 -> 2).
          Unit 392/392, negative 536/536, E2E 111 113 158 037 087 222 223 224 225 pass, 111 113 158 225
          under --differentiate too.
        - Radix 8 is live again (*225-fft-max-radix*).
        - STILL OPEN (not done): the other SPIR-V collectives (subgroup shuffles, ballots, 2D block I/O,
          DPAS) are still not convergent.  Marking them is what slowed int8 -- LLVM is exploiting the
          freedom.  A kernel whose subgroup collective sits under a duplicated branch would break the same
          way; none is known.  Revisit with a spec that shows one, then mark only that builtin.
        - The constant-table names now hash the VALUES (FNV-1a), deterministic across compiles.

[x] 211 FIXED (2026-12-19, branch bug-211-diff-compilation) -- TWO COMPILES IN ONE PROCESS GIVE DIFFERENT CODE.
        Found 2026-12-18 (225, BUG 210's PTX check).  Compiling the same NVIDIA benchmark kernel twice in one
        SBCL process (crisp.main::compile-files, initialize-compiler before each) gives different PTX: the
        first compile of chap0_naive's K loop is unrolled (10 global loads), the second is not (2).  In fresh
        processes the two are byte-identical.  So some compiler state survives initialize-compiler and
        changes codegen -- the in-process spec runner and the compile API (endeavour 184-208) both compile
        many kernels per process.  Not investigated: which state (a loop-unroll hint table? a cache?).
        Probe: put_temp_files_here/210-bench/ptxdiff.lisp (two compiles per process vs one per process).
        CAUSE: initialize-compiler calls (cffi:use-foreign-library libllvm); SBCL closes and reopens an
        already-loaded library, so LLVM-C.dll RELOADS with an empty target registry.  The Lisp guard
        *nvptx-target-initialized* survived the reload, NVPTX was never registered again, and
        %make-target-machine-for-module silently returned NULL: every PTX compile after the first in a
        process ran default<O3> with no target machine -- no NVPTX TTI, so no partial / runtime unroll.
        Not affected: the CLI (one compile per process; the IR corpus) and SPIR-V (never has a TM).
        Affected: the in-process spec runner (its PTX validators and the CUDA metal runs), the compile API,
        and so the crisp-gpu wheel (crisp-compile --serve helpers call initialize-compiler per compile):
        on CUDA every compile after a helper's first got less-optimized PTX.  Performance, not correctness.
        How it was found (put_temp_files_here/211/): pre-O3 IR of the two compiles byte-identical, post-O3
        not (probe.lisp); O3 alone 3x in one process stable (opt-only.lisp); O3 / initialize-compiler / O3
        flips it (bisect.lisp); TM non-NULL fresh, NULL after initialize-compiler, non-NULL once the guard
        is cleared (reload.lisp).
        FIX (src/compiler.lisp): %ensure-nvptx-target-initialized has no guard -- it calls the three
        LLVMInitializeNVPTX* every time (LLVM's registration is idempotent); the defvar is gone.
        %make-target-machine-for-module log:warns when an nvptx triple yields a NULL TM.
        CHECKED: chap0_naive compiled 3x in one process: 10 / 10 / 10 global loads, PTX and O3 IR identical
        (was 10 / 2).  Unit test tests/test-ptx-target-machine.lisp (reload LLVM-C as initialize-compiler
        does; NVPTX TM still non-NULL; O3 of an NVPTX loop identical and runtime-unrolled) -- FAILS with the
        old guard (control.lisp).  Unit all pass, negative 536/536, forward E2E 1992/1992,
        145 / 147 --differentiate 19/19, 9/9.
        Note: the reload also gives every compile a fresh LLVM global context -- left as is, it is what keeps
        in-process compiles matching the CLI.


[/] 212 FIXED (overlay, pending fold; 2026-12-20) -- A SCALAR SET! IN A LOOP / CONDITIONAL / NESTED SCOPE, READ AFTER IT, GOT A SILENTLY WRONG GRADIENT.

        MEASURED 2026-12-19 (endeavour 226, BMG, VERIFY-AUTODIFF).  226/06:
            (let ((j ..) (s 0.1))
              (dotimes (ii 4) (let ((i ..)) (set! s (+ s (* (~ w i) (~ v (+ (* 4ul j) i)))))))
              (set! (~ u j) (* s s)))
        v: analytical 0.1 = 2 * 0.1 * w2 (s at its BINDING), numerical and python 0.023.  Same with the
        square through a def-function, and with the accumulator inside an outer dotimes (probes m1-m3,
        put_temp_files_here/226/probes/).  226/05 (the FNO layer's second kernel: W v accumulated over
        channels, then GELU) is wrong in every input for the same reason: its bias gradient is exactly
        16 * GELU'(bias), the value before the loop.
        CAUSE (a hypothesis, consistent with every number): the backward's primal replay re-binds the
        forward's LET bindings and splices in only BUG 100's reductions and BUG 209's tile fills; a loop
        that set!s a variable is never re-run, so a read AFTER the loop sees the binding.  BUG 103 made
        the loop's own adjoint right for a running sum and BUG 105 refuses a loop whose BODY needs the
        per-iteration value (%ad-check-loop-carried-primals); neither looks at readers after the loop,
        so this is neither refused nor right.  docs: the AD chapter says a reassignment inside a loop
        body "is not verified yet".
        IMPACT: any dot product / weighted sum written as a loop accumulator and then fed to a nonlinear
        op -- every dense layer.  Linear uses (P1: no GELU) are right.
        CONFIRMED by the dumped backward (put_temp_files_here/226/dump-bwd*.lisp): 06's replay LET was
        (j ..) (s 0.1) (%anf-t-7 (* s s)) -- no loop between s and its reader.  WIDER than loops: the
        same silent wrong gradient for a set! inside a WHEN (probe c1: v analytical 0.6, true 1.8) and
        for a STRAIGHT-LINE set! in a nested scope (c2: 0.6 vs -0.4) -- BUG 100 versions only the
        kernel's top level.
        FIX (overlays/crisp-compiler-overlay.lisp, pending fold; all symbols %bug212- / *bug212-*,
        since %212- is endeavour 212's warp vote): %bug212-version-scalar-writes, an AD-path pass
        before ANF (called from %generate-backward-kernel-ast-base).  In every statement sequence BUG
        100 cannot reach, a statement that set!s a let-bound scalar V read by a LATER statement becomes
            (set! V e) ; rest  ->  (let ((V%Rn e)) rest[V->V%Rn] [(set! V V%Rn)])         straight line
            S ; rest           ->  (let ((V%Rn V)) S[V->V%Rn] rest[V->V%Rn] [(set! V V%Rn)])  S a loop /
                                                                                    conditional / let
        and S, sliced to its scalar computation (%bug212-slice), is re-run in the backward right after
        the V%Rn binding: in a nested scope at the head of %gfw-process-let's backward body
        (%bug212-scope-statement-replay), at the top level through BUG 209's keyed splice
        (%225-plan-top-level-replay -> %bug212-plan-top-level-statement-replay).  Readers before S
        keep V.  The write-back keeps a value carried across an enclosing loop's iterations.
        Refused, loudly: a replayed statement that reads an &out or a hand-filled scratch tile
        (%bug212-replay-check); a conditional whose own update needs the value before it, s := s * x
        (%bug212-check-conditional-replay, BUG 105's rule for loops); BUG 105's message names the
        user's variable (%bug212-user-name).  Nothing is versioned across a section marker (:epilogue):
        the first suite run caught 7 ring / MMA specs dying on it.
        CHECKED: 226/06 PASS (w 0.60688007, v 0.023000013 = python); probes m1-m3, c1, c2 PASS; r1
        (s := s * x in a when) and r2 (BUG 105 product) refused.  Unit 398/398.  --differentiate as CI
        runs it (--use-binary --skip-unit-tests): 1997/1998, the one failure 226/05 = BUG 213.

[/] 213 FIXED (overlay, pending fold; 2026-12-20) -- A SCRATCH-TILE READ USED ONLY THROUGH A LATER BINDING OF THE SAME LET IS NOT REPLAYED: THE BACKWARD READS AN EMPTY TILE.

        MEASURED 2026-12-20 (endeavour 226, BMG, VERIFY-AUTODIFF).  Probe p5 (put_temp_files_here/226/probes/),
        226/05 with the W v loop removed -- inside an outer dotimes, after ifft!:
            (let ((j ..) (sa (+ (~ bias oa) (real~ tile j))) ..) .. (set! (~ u ..) (gelu sa)))
        bias: analytical 5.4805074 = 16 * GELU'(bias) -- the tile read as ZERO; numerical 5.5578.  The
        backward (dumped, put_temp_files_here/226/bwdp5.txt) has the adjoint transform but never re-runs
        the forward fill + ifft!: no replay was requested.
        CAUSE: after ANF the read is its own binding, (%anf-t-49 (~ tile__real j)), and SA is a LATER binding
        of the SAME let, (sa (+ %anf-t-48 %anf-t-49)).  %ad-check-unresolved-primals (149) requests a
        replay only when the backward body MENTIONS the tile-read binding's own symbol; GELU's adjoint
        mentions SA, not %anf-t-49.  (A dependent bound in a NESTED let is caught: its replayed binding
        value mentions the read.)  %225-plan-top-level-replay (BUG 209) has the same test at the top
        level, so the same shape there is (by reading; not yet measured) missed too.
        Linear uses need no primal, which is why 225's specs (squares of the read itself) passed.
        LIKELY FIX: close the test over the let's own bindings -- a binding whose value mentions the read
        (transitively, in order) counts as a use of it -- in both places.
        FIX (overlay): %bug213-used-binding-names closes the usage test over later bindings (walked last to
        first: a binding is needed if the backward mentions it or a needed later binding's value does).
        Used by %ad-check-unresolved-primals and %225-plan-top-level-replay.
        CHECKED: 226/05 PASSES on BMG (xs, rs, w, bias, v all within 2.2e-5); unit 398/398; full CI-style
        --differentiate 1998/1998.  The top-level variant is fixed by the same change but not separately probed.

[ ] 214 grid-reduce! IN A 2-D / 3-D LAUNCH GIVES THE WRONG SUM (IT COUNTS ONLY THE X DIMENSION'S WORKGROUPS).
        Found 2026-12-24 (endeavour 227, while sharing the last-man ticket with when-is-last-workgroup).
        MEASURED on the BMG: global (16 16), local (8 8) = 2x2 workgroups, every thread contributes 1.0,
        default (last-man) strategy: out = 128, expected 256.
        OBSERVED IN THE CODE (src/analysis/ops.lisp): the three last-man lowerings
        (%fused-grid-reduce-last-man-form, %fused-grid-reduce-dependent-form, %grid-reduce-last-man-expand)
        pass (get-num-groups 0) as the ticket's workgroup total, index the partials by (get-workgroup-id 0),
        size-check them against (get-num-groups 0), and sum (get-num-groups 0) partials.  Other lowerings write
        a return-vec slot per (get-workgroup-id 0) too.  Nothing refuses a multi-dimensional launch.
        LIKELY MECHANISM (hypothesis, consistent with 128): the 2nd workgroup to arrive draws ticket 1 =
        ng0 - 1 and is elected; it sums 2 partial slots (workgroups that share an x id write the same slot) and
        resets the counter; the remaining two workgroups then elect again and rewrite out.
        LIKELY FIX: use the linear workgroup id (the +193-die-id-forms+ / %227-linear-group-id-form shape) and
        (get-total-groups) wherever these lowerings use dimension 0.  when-is-last-workgroup already counts the
        total.  Stop-gap: refuse a 2-D / 3-D launch with a clear error.  Also check :atomic / :cas (no partials,
        probably fine) and the --differentiate VJP.
        Probe: put_temp_files_here/227/probe214/99-probe-214-grid-reduce-2d.crisp (run it from a spec dir).
        ALSO SEEN (separate issue): (grid-reduce! #'+ 1.0 0.0 out) with a LITERAL value fails with
        ":local-scratch-vec is required"; the same call with the value bound in a let first compiles.

[ ] 215 crisp-compile SILENTLY IGNORES AN UNKNOWN FLAG, so a misspelt or mangled flag compiles the wrong thing.
        Found 2026-12-25 (endeavour 228).  MEASURED: `crisp-compile --bogus-flag f.crisp` exits 0 and compiles.
        This is the CLI half of BUG 144 (the negative runner keeps a CR on the last flag of a CRLF spec): 228's
        CRLF errors/04 ended its flags with "--differentiate\r", the compiler ignored it, compiled the FORWARD
        kernel and exited 0, and the runner reported "Compiler SUCCEEDED but should have FAILED" for a refusal
        that works.  (228's specs are LF now.)  The same silence hides a user's typo: --differentate builds a
        forward kernel without a word.
        LIKELY FIX: refuse an unknown argument that starts with "--", naming it and the nearest known flag.

[ ] 216 A SCRATCH VECTOR THE FORWARD FILLS WITH set! IS NOT REPLAYED IN THE BACKWARD: A VJP THAT READS IT SEES EMPTY SCRATCH.
        Found 2026-12-27 (endeavour 228, step 4).  MEASURED on the BMG, VERIFY-AUTODIFF: a kernel builds CSR
        offsets in workgroup scratch (thread 0 set!s (make-scratch-vector uint 5), sync-workgroup), then
        (reduce-segments #'+ A offs 0.0 C).  A at element 137: analytical 0.0, numerical 1.0.  It compiled
        under --differentiate with no warning.
        OBSERVED IN THE IR: the forward's `store i32 177` into the local offsets is absent from the _grad
        kernel; _grad takes the scratch as a fresh local argument, so it reads uninitialised workgroup memory.
        LIKELY CAUSE (hypothesis): 149's demand-driven replay (%ad-check-unresolved-primals, with BUG 213's
        closure over later bindings) requests replays for scratch TILE reads only; a VJP's backward form
        (here reduce-segments' :%broadcast) that names a scratch VECTOR filled by set! requests nothing.
        WHY IT IS FIXABLE: a differentiable kernel's inputs are read-only (&out), so forward scratch is a
        deterministic function of the inputs and the launch shape.  Two routes: (a) replay -- re-run the
        forward statements that write the scratch (and their barriers) at the top of the backward, as tiles
        already are; (b) checkpoint -- the forward copies the scratch to an implicit global buffer and the
        backward reads it (memory for time).  Distinct from cross-thread GRADIENT flow through scratch
        (BUG 073's class), which needs semantic VJPs.
        STOP-GAP (in place, overlay 228g): reduce-segments' VJP refuses offsets that are not a kernel input
        ("are not a kernel input"; spec 228-scan/errors/21).  Any future VJP that reads a computed index
        vector (gather, scatter, sort permutation) needs the same guard until this is fixed.  Not 1.0-blocking:
        passing the offsets as a kernel argument (the normal case) differentiates correctly (228/70-72).
        Probe: put_temp_files_here/228/seg/s72.crisp (the first cut of 228/72); s72-grad.ll is its backward.

[ ] 217 ON THE BMG, SLP-VECTORIZED INTEGER CODE COMPUTES WRONG RESULTS: THE -O3 SPIR-V MODULE IS WRONG WHERE THE UNOPTIMIZED ONE IS RIGHT.
        Found 2026-12-27 (endeavour 228, step 6b).  MEASURED on the BMG (L0, benchmarks/scan seg_flat fixture):
        reduce-segments :strategy :flat with a select-free "static" lane walk at V=8 (eight 64-bit
        candidate ends compared against element positions, summed into counts) gave wrong segment sums --
        uniform1 N=2003, 1 workgroup: 7 of 2003 wrong (want+1 / want+2), and 22 of 40 benchmark cases at
        2^19 / 2^24.  V = 2 3 4 5 6 7 12 16 were all right on the same data.  The Crisp expansion is right
        (a Python model of it, put_temp_files_here/228/sim_flat.py, is exact on the failing case).
        ISOLATED BY PIPELINE (probe env CRISP_228_PIPELINE, same module, same fixture and plan):
          unoptimized .temp.ll -> llvm-as -> llvm-spirv     0 <8 x i64>,  0 wrong
          default<O1>                                         0 <8 x i64>,  0 wrong
          default<O1>,function(slp-vectorizer)               54 <8 x i64>, 1643 wrong
          default<O2>  /  default<O3> (Crisp's SPV pipeline) 42 <8 x i64>,    7 wrong
        The SPIR-V carries the vectors (TypeVector ... 8 of i64, i32, i1); sub-group size is pinned 16
        (ExecutionMode 35), so it is not a SIMD-width mismatch.  Whether IGC or llvm-spirv's translation of
        the vector code is at fault is OPEN.
        ALSO MEASURED: LLVMPassBuilderOptionsSetSLPVectorization(opts, 0) (and ...SetLoopVectorization)
        before LLVMRunPasses("default<O3>") changes NOTHING -- the .opt.ll is byte-identical with and
        without it.  Turning SLP off therefore needs another route (an explicit pipeline, or fixing why the
        option is ignored).
        HYPOTHESIS (not tested): BUG 120 (inline integer ops "ran and stored nothing", SLP-vectorized into
        <4 x i32> / <4 x i1>) is the same defect.  Its note says it reproduced "with SLP + loop
        vectorization forced off" -- if that was forced through the pass-builder options, the toggle
        above shows it never took effect, and "NOT vectorization" was never actually tested.
        IN PLACE: 228's :flat keeps its select walk (correct at every V measured, and faster); the static
        walk is dropped (it was also slower).  Nothing else changed: the SPV pipeline is still default<O3>.
        DECISION (2026-12-28, made while Chris slept, for review; see 228 scan.md "Finishing 228"): SLP stays
        ON for now.  Nothing that ships is affected (the miscompile was seen only in the dropped static walk;
        every 228 spec and benchmark run is byte-exact).  Disabling SLP for SPIR-V changes every BMG kernel,
        so it waits for a full BMG benchmark pass and the BUG 120 re-test.  Still open: disable SLP for
        SPIR-V, or chase the IGC / llvm-spirv defect with a minimal module.
        Probes: CRISP_228_NO_SLP (the ineffective toggle) and CRISP_228_PIPELINE (pipeline override) were
        DELETED at the 228 fold; their source is the tail of put_temp_files_here/228-fold/overlay-with-probes.lisp
        (re-append the two defcfuns, the %run-passes-in-process copy and %228-per-lane-from-env to reuse them).
        Repro: put_temp_files_here/228/slpprobe/ (seg_flat.crisp, p_*.spv per pipeline -- runnable as is --
        and the fixture plan); the static-walk source is put_temp_files_here/228/patch/flat-walk-static.lisp,
        compiled with CRISP_228_PER_LANE=8.

[x] 218 FIXED (232, 2026-12-29; python/crisp_gpu, no compiler change) -- PYTHON LAUNCH OF A KERNEL WITH WORKGROUP-LOCAL
        SCRATCH (scan-vec, any :local implicit scratch) FAULTS WITH AN ILLEGAL MEMORY ACCESS.
        crisp_gpu/torch.py gave every implicit scratch param a freshly allocated DEVICE pointer.  On PTX a
        workgroup-local scratch's POINTER slot takes an OFFSET into the dynamic shared block
        (crisp_launch_param_shared_offset), not an address, so the kernel indexed shared memory with a
        global pointer.  The C hoist always did this right; no Python test had ever launched such a kernel.
        Present in the released 0.5.0 wheel (pod run 2 A/B: 0.5.0 faults the same way).
        FIX: crisp_gpu/cuda.py CudaModule.launch -- if crisp_launch_param_shared_offset(L,p) is not
        CRISP_NO_SHARED_OFFSET, put the offset in the pointer slot; else allocate.  torch.py now inherits it.
        Verified: tests/api/test_dlpack_cuda.py scan_vec_inclusive cases on L4 + RTX A4000 (pod runs 3, 4),
        compute-sanitizer 0 errors.  Evidence: tests/spec/232-dlpack/dlpack.md "Pod run 2".

[ ] 219 THE HOISTERS BUILD C IDENTIFIERS FROM IMPLICIT SCRATCH NAMES, WHICH CARRY LISP PUNCTUATION.
        Found 2026-12-30 (234).  A function named with a ! (or ?, *) that allocates scratch gets an implicit
        argument WCNT_FROM_SORT-WORKGROUP!_3; hoist-l0 / hoist-cuda substitute only - for _ and emit
        `uint64_t wcnt_from_sort_workgroup!_3_byte_size`: the host .cpp does not compile.  BUG 171's device-side
        rule (%171-llvm-symbol-name) does not reach the ~25 hand-copied (substitute #\_ #\- ..) sites in
        src/hoist-l0/main.lisp and src/hoist-cuda/main.lisp.
        WORKAROUND: keep scratch out of a punctuated function (the sort prelude allocates in sort-radix).
        FIX: one C-identifier helper in src/hoist/codegen-base.lisp used by both hoisters.

[/] 220 FIXED (234, overlay, pending fold) -- A TEMPLATE COULD NOT INFER T FROM A (vector T :address-space A ..) ARGUMENT.
        The signature was matched as written against the argument's canonical (tensor ELEM 1 A ..); that failed,
        and ensure-template-instantiation's fallback then used the ARGUMENT TYPES as the type parameters
        (T = the whole tensor type), which died in validation: "Template argument mismatch for N. Expected type
        INTEGER, got 1 (SYMBOL)".  FIX: %soa-canonical-template-sig matches such a signature canonically.
        The FALLBACK itself (argument types taken as type parameters when inference fails) is still there and
        turns any inference miss into a confusing error -- worth its own look.

[/] 221 FIXED (234, overlay, pending fold) -- A FUNCTION WITH A FUNCTION PARAMETER AND AN INLINE STORAGE SPEC HAD NO CALLABLE OVERLOAD.
        #'((vector float :address-space :local :align :compact) #'(float float => bool) => uint): "No matching
        function overload found for 'PICK'".  Such a function becomes an implicit template whose signature holds the
        MANGLED parameter type (TENSOR_FLOAT_1_LOCAL_COMPACT_LAST), which no argument matched; an alias (sf) worked.
        FIX: a mangled TENSOR_ symbol in a template signature is matched as its unmangled list.
        Repro: put_temp_files_here/234/proto/hof4.crisp (control hof5.crisp).

[/] 222 FIXED (234, overlay, pending fold) -- SCRATCH INSIDE A TEMPLATED FUNCTION: "Missing implicit argument".
        Pass 1 scanned only the module's own def-functions, never a template's body, so its make-scratch-* or
        implicit-scratch form (scan-workgroup ..) registered no implicit argument.  FIX: Pass 1 scans every template
        the call graph reaches and records its scratch counter range per template; Pass 2 compiles each instance
        with the counter rebound to it (tests/spec/234-sort/sort.md, step 1).  Under --single-pass the carrier
        look-ahead (scan-for-carriers) scans callee templates first, with the same ranges.

[/] 223 FIXED (234, overlay, pending fold) -- AN IMPLICIT TEMPLATE (A FUNCTION WITH A FUNCTION PARAMETER) DROPPED ITS DECLARATIONS.
        detect-and-register-implicit-template rebuilt the def-function with only its signature, so a grid function
        with a function parameter lost (grid-function): "SYNC-WORKGROUP is only valid inside a kernel".

[/] 224 FIXED (234, overlay, pending fold) -- --differentiate AND THE WORKGROUP SORT: A BROKEN _grad MODULE, AND TWO SILENTLY WRONG GRADIENTS.
        (a) A _GRAD companion was attempted for the sort's grid functions, failed half-built and left a function
            with no terminator: llvm-as refused the _grad module even when the sorting kernel was forward-only.
        (b) A differentiated kernel sorting FLOATS: the backward walk passed over the sort -- silently wrong
            gradient (BUG 073's shape).  Now refused, naming the gap.
        (c) Sorting INTEGER keys, then reading them: the primal replay did not re-run the sort and the backward
            read them unsorted -- analytical 61 against 2.0 (234/30).  The sort is now a replay filler, as fft!.

[x] 225 FIXED (234, src/hoist/codegen-base.lisp) -- A STRUCT MEMBER OF TYPE uint WAS EMITTED AS C `uint` IN THE HOST CODE.
        %hoist-scalar-member-cpp-type spelled a member by its Crisp name: uint (not a C++ type -- the L0 host .cpp did
        not compile), long (32 bits on Windows), bool (a 4-byte int at the ABI).  Now crisp-type-to-cpp-type's spelling.

[x] 226 FIXED (234, 2026-12-31) -- crisp_gpu CANNOT LAUNCH A KERNEL WHOSE GRID IS (global-size :derive-from X :strategy :strided).
        FOUND 2026-12-31 (234, C9, H100 pod): crisp_gpu.cuda.CudaModule.launch -> crisp_launch_compute fails with
        ":strategy :strided sizes the grid by occupancy: set how many groups can be resident
        (crisp_launch_set_resident_groups)".  The launcher never calls crisp_launch_set_resident_groups, so every
        :strided kernel -- the guide's most common spelling -- is unlaunchable from Python (PyTorch, CuPy, JAX alike).
        No Python test had one (232's kernels use :set-to).
        WORKAROUND: a fixed (global-size :set-to N) and a loop over the work (python/crisp_gpu/sort_radix.crisp).
        LIKELY FIX (hypothesis): before crisp_launch_compute, query occupancy for the function
        (cuOccupancyMaxActiveBlocksPerMultiprocessor with the launch's local size and shared bytes) x the SM count,
        and pass it to crisp_launch_set_resident_groups -- what the CUDA hoist's launcher does.  Positive control:
        put_temp_files_here/234/c9/launch_check.py (GPU-free) fails on a :strided kernel today.
        FIX (python/crisp_gpu/cuda.py, CudaModule.launch): when crisp_launch_compute fails, compute again with a
        provisional resident count of 1 (resident groups are read only on the :strided path, crisp.c), read the
        shared bytes, ask cuOccupancyMaxActiveBlocksPerMultiprocessor x the SM count (cached per kernel, threads,
        shared), set it, compute a third time.  Kernels whose first compute succeeds take today's path unchanged.
        VERIFIED: GPU-free, the real launch() with a fake libcuda (put_temp_files_here/234/c9/strided_nogpu.py):
        grids 800 / 400 as the fake's occupancy says; the pre-fix cuda.py FAILS with the message above.  H100: the
        new Generic.test_strided_grid (tests/api/test_dlpack_cuda.py: the guide's `scale` kernel exactly, and a
        256-thread one; grid = the driver's occupancy x SMs, smaller than the work, every element checked) FAILS
        on the pre-fix launcher with the BUG 226 message and passes on the fixed one; the whole suite 19/19 (5
        skipped: no CuPy / JAX on the image); crisp_gpu.torch.sort 97 rows, all correct.

[x] 227 FIXED (236, 2026-12-31) -- crisp_gpu.cuda.launch COSTS ABOUT 0.5 ms OF HOST TIME PER LAUNCH.
        FOUND 2026-12-31 (234, C9, H100 pod): crisp_gpu.torch.sort (about 17 launches) takes 9220 us at 2^24 keys;
        the same kernels from the GPU MODE module (one cached argument array per launch) take 654 us.  At 2^27:
        10169 against 4315 us.  Not the GPU work: the module's kernels are the shipped sort's, launched lean.
        MEASURED (Docker, no GPU, put_temp_files_here/234/c9/capi_timing.py): the C API calls a launch makes are
        about 185 us for a 78-slot kernel (slot sizes / types 98 us, crisp_param_slot 68 us, the launch object 19 us)
        -- about 1 us a call, so NOT an IPC round trip.  The rest (an estimated 300 us a launch) is unmeasured:
        suspects the DLPack import of every tensor on every launch (torch __dlpack__ with a stream: an event and a
        wait each time), struct packing, ctypes buffers.
        LIKELY FIX (hypothesis): cache per kernel what does not change between launches (slot sizes / types,
        param -> slot map, the launch object for the same extents), and read a tensor's pointer without a full
        DLPack exchange when the same tensor was checked before.  Measure first: a per-step profile on a pod.
        PLANNED: endeavour 236 (tests/spec/236-launch-overhead/launch-overhead.md), after the 234 fold.
        CAUSE (measured, 236): the launcher re-asked the compile API every per-kernel fact on every launch (276 us
        a launch GPU-free: 27 slot lookups, per-slot buffers and types, a pointer array); PyTorch's __dlpack__
        with a stream is 21 us a tensor on top.
        FIX (python/crisp_gpu/{cuda,torch,_dlpack}.py): a per-kernel plan of slots read once; the launch object's
        answer cached per exactly its inputs (integer scalars, tensor extents); one struct pack into a per-thread
        block; a Buffer, and a torch tensor on PyTorch's current stream, read directly (_dlpack.Array.direct).
        Off the current stream the DLPack path is unchanged.
        VERIFIED: GPU-free, the driver calls of 99 launches are identical to before (packed bytes included);
        tests/api/test_launch_nogpu.py (warm = cold, 0 API calls on a repeat; positive-controlled) in
        scripts/test-wheel.sh.  H100 (dev236 wheel, one pod): crisp_gpu.torch.sort 2^24 4784 -> 875 us (torch.sort
        1241), 2^27 6339 -> 5377; host per launch 135 -> 18.6 us; test_dlpack_cuda.py 22/22, c9 84/84.

[ ] 228 A RUNTIME (sizeof T) IN A KERNEL COMPILED WITH --differentiate FAILS: "Function SIZEOF is not differentiable".

        FOUND 2027-01-01 (238, 03-sizeof under --differentiate; the same kernel with every c-t form stripped fails
        the same way, so it is not 238's).  sizeof is a constant: its operand is a type, it reads no variable, so it
        is inactive and its gradient is zero.  The backward walk has no clause for it and errors.
        NOT a skip-list entry (%backward-skip-fn-p is for non-values; sizeof is a value).  LIKELY FIX (hypothesis):
        treat it as a literal -- the walk's constant case -- or let %active-scalar-vars find it inactive.
        Positive control: put_temp_files_here/238/strip/03-sizeof.crisp, crisp-compile --differentiate.
        238/03-sizeof carries SKIP-WITH[--differentiate] naming this bug.

[ ] 229 A TEMPLATE FUNCTION INSTANTIATED AT TWO TYPES IN ONE MODULE GETS ONE _GRAD: the second instantiation has none.

        FOUND 2027-01-01 (238, 06-template-bodies under --differentiate).  put_temp_files_here/238/bug229.crisp: a
        (with-template-type (T) (def-function twice ...)) called from a float kernel and from a double kernel fails
        "No matching function overload found for 'TWICE_GRAD' with argument types (DOUBLE FLOAT)".  One kernel
        alone (float, or double via to-double) compiles.  The _GRAD name looks unmangled per instantiation, so the
        second instantiation finds the first's gradient (hypothesis).  Not 238's: no c-t form is involved.
        238/06-template-bodies carries SKIP-WITH[--differentiate] naming this bug.

[ ] 230 --differentiate FAILS WHEN A KERNEL PASSES LOCAL SCRATCH HANDLES (AND A STRUCT) TO A HELPER FUNCTION.

        FOUND 2027-01-01 (238, 04-type-of-and-properties; stripped of c-t forms it fails the same way).  A kernel binds
        (make-scratch-cell long), (make-scratch-vector half 8), (make-scratch-matrix int 4 4) and (make-tagged :n 3)
        and passes them with (~ A i) to a helper that returns a float.  The message depends on which argument is
        left out (put_temp_files_here/238/strip/04-no-*.crisp):
          all four:        "No matching function overload found for '~' with argument types (FLOAT)."
          without the cell: "fill-tile: first argument must be a tile (vector / matrix / tensor)."
          without v or m:  the '~' message again
          without the struct: "Unknown variable C_GRAD."
        So the scratch CELL is involved in at least two of them.  Not 238's.  Repro: put_temp_files_here/238/bug230.crisp.
        238/04-type-of-and-properties carries SKIP-WITH[--differentiate] naming this bug.

[ ] 231 A def-kernel NAMING AN UNDEFINED TYPE ALIAS FAILS WITH "The lists of keys and data are of unequal length."

        FOUND 2027-01-01 (238 probe: the guide's first kernel without its two def-type lines).  (def-kernel k (A &out B)
        (declare #'(in-vec &out out-vec => nil) ...)) with no in-vec / out-vec defined: the error is a Lisp PAIRLIS
        inside the compiler, not a message saying in-vec is not a type.  Expected: "in-vec is not a type" (or the
        unknown-type error sizeof already gives).

[ ] 232 (type-max T) / (type-min T) IN A DIFFERENTIATED KERNEL BODY: "Function TYPE-MAX is not differentiable."

        FOUND 2027-01-01 (240, writing 02-type-positions).  A kernel with an input that stores (type-max uint), alone
        or inside (min (to-uint (~ A i)) (type-max uint)), fails under --differentiate; the same kernel with
        (to-uint 7) in its place compiles.  046/03 escapes only because its kernel has no inputs (nothing to
        differentiate).  type-max / type-min are constants: their derivative is zero, like a literal's.  Same family
        as 228 (runtime sizeof).  Repro: put_temp_files_here/240/bugs/bug232.crisp (compile with --differentiate).
        240's specs keep type-max out of differentiated kernels (02) or skip --differentiate for 229 anyway (03).

[ ] 233 A def-function NAMED LIKE A BUILT-IN OPERATOR IS SILENTLY SHADOWED BY IT.

        FOUND 2027-01-01 (240, writing 02-type-positions).  (def-function widen (a) (declare #'(int => ulong))
        (to-ulong a)) is accepted, but a call (widen (~ A i)) reaches the built-in widen (endeavour 203, the identity on
        basic types), so the call is an int: "set!: storing a int into an element of type ulong".  No message says
        the name is taken.  Expected: def-function refuses a built-in operator's name ("widen is a built-in
        operator"), or the user's function wins -- refusing is the safer.  240's errors/09 and 11 refuse the same
        clash for def-type-function.  Repro: put_temp_files_here/240/bugs/bug233.crisp.

[ ] 234 A TEMPLATED FUNCTION WHOSE PARAMETER DOES NOT REACH ITS RESULT: "Unsupported form 'NAME_GRAD' found in function body."

        FOUND 2027-01-01 (240, 03-templates under --differentiate).  (with-template-type (T) (def-function top-of (x)
        (declare #'(T => uint)) (to-uint 7))), called once from a kernel at int: the kernel's backward walk calls
        TOP-OF_GRAD, which is never generated.  With the result depending on x -- (to-uint x), or the identity -- it
        compiles; so does the same function written without a template (240's 03 twin).  Probably the template
        path of 219's inert pre-registration (a function with no differentiable params is marked inert only when
        it is not a template).  No type function involved.  Repro: put_temp_files_here/240/bugs/bug234.crisp.
        240/03-templates skips --differentiate for this and for 229.

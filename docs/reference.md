# Crisp Codebase Reference

Generated on 2026-12-24T18:55:23.624325Z

## File: `C:\Users\cperk\Documents\crisp-man\src\analysis\control.lisp`

### DEFUN `%MMTS-ACCUMULATOR-MAP-TARGET`
- **Args**: `(REDUCTION-BODY C-TILE)`

  > The target symbol of a map-elements! applied to the ACCUMULATOR anywhere in REDUCTION-BODY,  >    or NIL.  The accumulator is either C-TILE itself or the accum binding of a via-tile in the  >    body.  Walks structurally; deliberately does not use an escape construct, because `return`  >    in :crisp.compiler is Crisp's RETURN macro, not cl:return.


---
### DEFUN `%MMA-OPERAND-FRAGMENT-P`
- **Args**: `(TY COOP-DIMS)`

  > T when TY is an MMA *operand* (A or B) fragment rather than an accumulator.  >   >    PTX: by record name -- the fragment records are register-fragment-{a,b,acc}-<elem>-<MxN>.  >    SPV: by the cooperative matrix's Use operand, which COOP-DIMS carries as its third element  >    (0 = A, 1 = B, 2 = Accumulator); that is the authoritative encoding, so it is read rather  >    than re-derived from the type list.


---
### DEFUN `%MAP-ELEMENTS-FRAGMENT-FIELDS`
- **Args**: `(FRAG-TYPE)`

  > The number of scalar ELEMENTS per invocation in a PTX fragment record type, or NIL if  >    FRAG-TYPE is not one.  >   >    Endeavour 159: DERIVED from the record's own member list instead of a hardcoded case.  The  >    fragment records declare one field per element (tf32 A 16x8 -> 4, B 8x8 -> 2, acc -> 4;  >    fp16 A 16x16 -> 8, B 16x8 -> 4), so the member count IS the element count and a new record  >    cannot fall out of sync with a second table.  REGISTERS are a different number at 16 bits  >    (elements * width / 32) and are tracked separately by %ptx-note-register-demand.  >   >    Hopper wgmma accumulators are minted as flat f32 records by %ensure-wgmma-acc-type and keep  >    their own dimension-derived count (N/2 f32 registers per thread across the warpgroup).


---
### DEFUN `ANALYZE-MAP-ELEMENTS`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (map-elements! TARGET #'FN) -> apply the unary FN to every element of TARGET, in place.  >   >    Endeavor 150.  TWO LOWERINGS, because the vendors represent a fragment differently:  >   >      PTX   a record of scalar fields, count known at compile time -> UNROLLED fieldwise onto  >            %construct-struct / %extract-struct-member, which already exist.  >      SPV   an opaque cooperative matrix whose per-invocation component count is a RUNTIME  >            value (OpCooperativeMatrixLengthKHR) -> a semantic-coop-op :map node that codegen  >            turns into a LOOP, rewriting each component through the variable's own alloca via  >            OpAccessChain.  >   >    Both are elementwise and layout-agnostic: neither learns which logical (row, col) a register  >    or component holds, which is why this is portable and why layout-aware epilogues are out of  >    scope.  A whole register TILE is handled earlier, in %explode-rewrite-body-form, which  >    expands it to one of these per fragment.  >   >    Endeavour 159: A/B OPERAND fragments are REFUSED.  See the header above -- this was reachable  >    by accident and silently wrong at 16 bits.  >    Endeavour 210 (D-210-5): a tcgen05 accumulator TARGET is refused first, naming :transformF  >    -- it lives in tensor memory, not registers, and its only readers are the stores.


---
### DEFUN `ANALYZE-MAP-ELEMENTS-VJP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%map-elements-vjp! ADJ PRIMAL #'F_GRAD [IDX]) -> adj[i] <- F_GRAD(primal[i], adj[i]).  >   >    IDX is bookkeeping for the tile explosion (see %emit-map-vjp-explode) and is inert here: by  >    the time this analyzer runs, both operands are already single fragments.


---
### DEFUN `%PARSE-CLUSTER-SIZE-DECL`
- **Args**: `(DECL KERNEL-NAME DECLARATIONS)`

  > Validate a (cluster-size ...) declaration and return its dims as a 3-list (x y z),  >    padding absent axes with 1.  Returns NIL when DECL is NIL.  >   >    Refuses, with a message that says WHY rather than merely that a key is unknown:  >      * :derive-from  -- cluster-size is consumed at CODEGEN, so its shape cannot come  >                         from a host-side runtime value.  Every sibling declaration in  >                         the enqueue family is advisory; this one is not.  >      * a missing or non-integer :set-to  >      * rank > 3, or rank exceeding an explicit :tile-shape  >      * extent > 8 (the portable maximum; 16 needs a non-portable opt-in the hoist  >                    does not yet emit)


---
### DEFUN `%EFFECTIVE-CLUSTER-DIMS`
- **Args**: `(DISPATCH DECLARED)`

  > The cluster dims codegen ACTUALLY built for this kernel, as recorded by  >    %apply-cluster-dims-attribute.  >   >    Falls back to (1 1 1) when no codegen pass ever stamped one -- which is the honest  >    answer, since a kernel whose PTX carries no cluster directive forms clusters of one.  >    DECLARED is accepted for symmetry with the caller but deliberately NOT used as a  >    fallback: reporting the declaration as though it were the outcome is the exact  >    confusion this field exists to prevent.


---
### DEFVAR `*TS-GRID-BINDINGS*`

  > The enclosing tile-stride's loop variables, IN AXIS ORDER, during analysis of its body.  >    Endeavor 152: the multicast eligibility test needs to know which symbol is bound to a  >    clustered axis.  Nothing else tracked this.


---
### DEFVAR `*CURRENT-KERNEL-CLUSTER-DIMS*`

  > The normalised (x y z) cluster dims of the kernel currently being analysed, or NIL.  >    Bound by internal-def-function so a load-tile deep in the body can consult it without  >    having to rediscover which kernel it is inside.


---
### DEFUN `%FORM-MENTIONS-SYMBOL-P`
- **Args**: `(FORM SYM)`

  > T if SYM appears anywhere in FORM.  Symbol identity, not name equality -- a coordinate  >    built from a DIFFERENT variable that happens to share a name is a different variable.


---
### DEFUN `%MULTICAST-REQUESTED-P`
- **Args**: `(KEY-ARGS)`

  > T if KEY-ARGS asks for a multicast.  >   >    Crisp has no boolean literal yet -- `true` and `false` are still pending -- so the value  >    arrives as a bare symbol and a naive non-NIL test would read `:multicast false` as a  >    REQUEST.  Treat NIL and anything named FALSE as 'no'.  When the real literals land this  >    predicate keeps working unchanged.


---
### DEFVAR `*MULTICAST-CLUSTER-DIMS*`

  > Bound by analyze-load-tile-expression around its delegation when the load carried a  >    validated :multicast, so the TMA analyzer can tag the node it builds.


---
### DEFUN `%MULTICAST-1D-EXTENT`
- **Args**: `(DIMS)`

  > The extent of a 1-D cluster, or NIL if DIMS clusters more than one axis.  >    v1 supports only 1-D: the mask is then cluster-wide constant.


---
### DEFVAR `*CLUSTER-BARRIER-BINDINGS*`

  > Barrier binding SYMBOL (or ring symbol) -> T when declared :mode :cluster.  >    Parallel to *async-barrier-modes*, which records the OBJECT kind; this records the REACH.


---
### DEFUN `%CLUSTER-BARRIER-P`
- **Args**: `(BARRIER-FORM)`

  > T if BARRIER-FORM names a barrier declared :mode :cluster.  >    Mirrors async-barrier-mode-of: accepts the barrier SYMBOL or a (ring-get RING i) form,  >    in which case the RING's declaration governs (every slot shares it).


---
### DEFVAR `*CURRENT-KERNEL-IS-BACKWARD*`

  > T while analysing an AD-generated backward kernel (its name ends _GRAD).  >    Lets a check tell 'the user wrote this' from 'the differentiator generated this'.


---
### DEFUN `%CLUSTER-AXIS-STRIDES`
- **Args**: `(DIMS)`

  > Rank strides for a cluster shape.  PTX linearises %cluster_ctarank with x fastest, and  >    Crisp's cluster-size list is in that same order, so stride[0]=1, stride[1]=d0, ...


---
### DEFUN `%CLUSTER-AXIS-SREG`
- **Args**: `(AXIS)`

  > NVVM special-register name for a cluster axis index.


---
### DEFUN `%MULTICAST-MASK-PATTERN`
- **Args**: `(DIMS GROUP-AXES)`

  > The ctaMask for a multicast group anchored at the cluster origin, as a compile-time integer.  >   >    Every combination of coordinates on the GROUP axes contributes one bit, at that  >    combination's linearised rank.  Shifting this pattern by a workgroup's position on the  >    NON-group axes slides it onto that workgroup's own slice of the cluster.


---
### DEFUN `%MULTICAST-GROUP-EXTENT`
- **Args**: `(DIMS GROUP-AXES)`

  > How many workgroups one multicast serves: the product of the group axes' extents.


---
### DEFUN `%MULTICAST-AXIS-PLAN`
- **Args**: `(DIMS GRID-LIST LOCATION &KEY (ERRORP T))`

  > Classify each clustered axis as INVARIANT (the tile is identical across it, so the axis  >    joins the multicast group) or VARYING (the workgroups want different tiles).  >   >    Returns a plist (:dims :group-axes :extent :pattern), or NIL when ERRORP is false and the  >    request cannot be honoured.  This is the SINGLE place the group is decided; the validator,  >    the analyzer and codegen all read its answer rather than each re-deriving it.


---
### DEFUN `%VALIDATE-MULTICAST-REQUEST`
- **Args**: `(GRID-LIST LOCATION)`

  > Refuse a `:multicast` that cannot be honoured, naming the reason.  >   >    `:multicast` is an ASSERTION, not a directive: the user says 'I expect this load to  >    multicast' and the compiler either does it or refuses.  A load that quietly declined would  >    be a silent bandwidth regression no correctness test can see -- which is why the key is  >    explicit rather than inferred.  >   >    Endeavor 152 step 10a: the axis classification now lives in %multicast-axis-plan, which  >    accepts an N-D cluster provided the tile is invariant along at least one clustered axis.


---
### DEFUN `%ENUM-TYPE-FOR-BRANCH`
- **Args**: `(TYPE)`

  > The set of enumerations a branch of TYPE could belong to: for (keyword :k) every enum  >    holding :k; for an enumeration name, just that name; otherwise NIL.


---
### DEFUN `ENSURE-BRANCH-COMPATIBILITY`
- **Args**: `(THEN-NODE ELSE-NODE LOCATION)`

  > Unifies types of then/else branches. Returns (values unified-type new-then new-else).  >    ADV-007: two enum-valued branches -- e.g. (if c :mul :add), whose keyword literals each  >    have their own singleton type -- unify to their single common enumeration.


---
### DEFUN `%EXTRACT-KEY-ARG`
- **Args**: `(KEY-ARGS KEYWORD DEFAULT)`

  > Parses a &key-style plist KEY-ARGS for KEYWORD, returning its value or  >    DEFAULT if absent.  Phase 1a helper for load-tile-at / store-tile-at  >    keyword parsing.


---
### DEFUN `%TLC-TRANSPOSE-PERMUTATION`
- **Args**: `(N TRANSPOSE-FORM LOCATION)`

  > Returns the coord permutation list implied by TRANSPOSE-FORM for a tile of  >    arity N.  Returns NIL for identity (no transpose).  Errors on invalid  >    combinations.  Phase 1a: only NIL and T are supported; explicit permutation  >    lists are deferred.


---
### DEFUN `%TLC-COOP-LOOP-SKELETON`
- **Args**: `(N TILE-SYM LOCAL-BINDINGS TILE-COORD-SYMS TILE-EXTENT-SYMS
              LID-SYMS LWS-SYMS INNER-FORM CL-PKG)`

  > Builds the cooperative N-dim workgroup-strided nest used by  >    load-tile-at and store-tile-at.  At each level:  >      (dotimes (K_k TE_k LWS_k)  >        (let ((tile-coord-k (+ K_k LID_k)))  >          (when (< tile-coord-k TE_k)  >            <inner>)))  >    Returns the nested form.  Local-bindings is the outer let's binding list  >    (passed through unchanged; caller adds tensor/extent/lid/lws bindings).  >    Tile-coord-syms / tile-extent-syms / lid-syms / lws-syms must be lists of  >    length n.


---
### DEFUN `%TLC-SOURCE-COORD-EXPRS`
- **Args**: `(N ORIGIN-SYMS TILE-COORD-SYMS PERM PLUS-SYM)`

  > Returns a list of N source-coord expressions: source-coord[k] = origin[k]  >    + tile-coord[perm[k]].  PERM is NIL for identity (no transpose) or a  >    permutation list of length N.


---
### DEFUN `%TLC-ALL-IN-BOUNDS-FORM`
- **Args**: `(N SRC-COORD-EXPRS GLOBAL-EXTENT-SYMS LT-SYM AND-SYM)`

  > Builds an AND of per-dim bounds checks: (and (< src-coord[k] ge[k]) ...).  >    For N=1, returns just the single comparison.


---
### DEFUN `%EXPAND-LOAD-TILE-AT-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (load-tile-at SRC TILE (ORIGIN...) &key (identity 0) transpose).  >    Returns a let/dotimes/when nest that cooperatively loads the tile, ending  >    with (sync-workgroup).


---
### DEFUN `%EXPAND-ASYNC-LOAD-TILE-AT-FORM`
- **Args**: `(EXPR LOCATION)`

  > Async (cp.async) expansion of (load-tile-at SRC TILE (ORIGIN...) &key (identity 0)  >    transpose barrier).  Cooperative cp.async copy + commit_group; the matching await  >    emits wait_group(0).


---
### DEFUN `%EXPAND-STORE-TILE-AT-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (store-tile-at TILE DEST (ORIGIN...) &key transformF transpose).  >    Returns a let/progn nest with (sync-workgroup) BEFORE and AFTER the  >    cooperative store loop.  TransformF is applied per-element (unary).


---
### DEFVAR `*IN-DIVERGENT-CONDITIONAL*`

  > T when the analyzer is currently inside a thread-divergent if/when/unless/cond  >    branch (i.e. the conditional's test was not constant-folded).  Used by the  >    load-tile-at / store-tile-at analyzers to reject placement that  >    would deadlock at their internal sync-workgroups.  >   >    Compiler-generated workgroup-uniform whens (e.g. the per-dim bounds check  >    that wraps tile-stride / hardware-stride :workgroup-idx bodies) use the  >    internal %uniform-when form instead, whose analyzer does NOT set this flag.


---
### DEFVAR `*LOOP-EXIT-CONTEXT*`

  > Endeavour 184: what (return-from-loop) would leave, while a loop body is analysed.  >    NIL    -- no enclosing dotimes-family loop: return-from-loop is refused (D3).  >    :PLAIN -- dotimes or a non-+ 172 variant: return-from-loop is allowed.  >    :PLUS  -- a + loop, which promises a uniform trip count: refused (D2).  >    Bound by %analyze-loop-with-unroll, which every dotimes-family analyser goes through.


---
### DEFVAR `*IN-EARLY-EXIT-LOOP*`

  > Endeavour 184 D4: T while analysing the body of a loop that can exit early, or anything nested in  >    one.  A barrier there is refused: a thread that has left never reaches a later iteration's barrier.


---
### DEFVAR `*IN-WARP-SPEC-BLOCK*`

  > Endeavor 139 (Chapter 3), decision B: T when analyzing the body of a  >    with-warp-specialization role block.  Such a block is warp-DIVERGENT (different warps run  >    different roles), which sets *in-divergent-conditional* — but a :block (TMA) load-tile there is  >    SAFE: it is leader-issued and mbarrier-tracked, with no workgroup collective to deadlock.  So  >    %tlc-check-not-divergent relaxes when this is set.  A workgroup collective (sync-workgroup, a  >    cooperative :linear load) inside a role block WOULD deadlock and is rejected separately.


---
### DEFUN `%194-LANE-INDEX-FORM-P`
- **Args**: `(FORM)`

  > Endeavour 194: T when the SOURCE FORM is the local thread index, possibly cast, or a variable already  >    known to hold it (*194-lane-index-names*).


---
### DEFUN `%194-CALL-IN-SCOPE`
- **Args**: `(UNIFORMITY REASON THUNK)`

  > Endeavour 194: calls THUNK to analyse code governed by a condition / bound / exit of UNIFORMITY.  >      :uniform      -- every thread arrives together: nothing changes.  >      :warp-uniform -- whole warps arrive together: barriers are refused (*in-divergent-conditional*),  >                       warp collectives stay legal.  >      otherwise     -- lanes may split: both are refused (*in-lane-divergent* too).  >    REASON (:conditional or :loop-bound) only picks the refusal message.  Also lowers *194-loop-level*  >    (the level a return-from-loop inside records) and bumps *divergent-scope-depth* (set! taint) for a  >    lane-divergent scope, as the conditional and loop analysers always did.


---
### DEFUN `%194-NOTE`
- **Args**: `(KIND NAME LOCATION &OPTIONAL NESTED)`

  > Endeavour 194: records that a barrier (KIND :barrier) or warp collective (:collective) named NAME was  >    analysed at LOCATION -- into the innermost loop, which judges it against its exits when it ends, and  >    into the summary of the function being compiled, which its call sites are checked against.  NESTED  >    (a call: the callee may loop) marks it for the SPIR-V rule in %194-judge-loop.


---
### DEFUN `%194-BARRIER-REFUSAL`
- **Args**: `(NAME-STR SCOPE-WORD LOCATION)`

  > Endeavour 194: the error for a barrier NAME-STR (every thread of the SCOPE-WORD must reach it) in code  >    only some threads reach.  The :conditional wording is the original one (specs pin its phrases).


---
### DEFUN `%194-COLLECTIVE-REFUSAL`
- **Args**: `(NAME LOCATION)`

  > Endeavour 194: the error for warp collective NAME in code that only some lanes of a warp reach.


---
### DEFUN `%194-JUDGE-LOOP`
- **Args**: `(RECORD)`

  > Endeavour 194: judges a finished loop's barriers and collectives against its exits (184 D4, made  >    two-level).  The exit level is the lowest of the loop's return-from-loop levels (:uniform when it has  >    none).  >      A warp collective is refused only for a lane-divergent exit: a warp-uniform exit lets whole warps  >      leave together, so every lane still inside has all of its warp (F1).  >      On any target but PTX (SPIR-V, or :generic IR that may become SPIR-V) a collective in a NESTED loop  >      (or behind a call) is refused even so: BMG mis-executes it (BUG 141, decision D-194-7).  >      A BARRIER is refused for ANY exit, as 184 D4 had it.  A workgroup-uniform exit would be safe by the  >      execution model, but BMG mis-executes a barrier in any loop holding a return-from-loop -- even one  >      never taken (BUG 141) -- so the relaxation stops at collectives (decision D-194-6).  >    Afterwards each variable the loop set! is lowered to the exit level: threads that left early hold an  >    older value.


---
### DEFUN `ANALYZE-%UNIFORM-IF-IMPL`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Internal-use: structurally identical to analyze-if-expression-impl but  >    does NOT bind *in-divergent-conditional* on the two-branch path.  Use  >    only from compiler-generated forms whose conditions are guaranteed  >    workgroup-uniform.


---
### DEFUN `ANALYZE-%UNIFORM-WHEN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Internal: like when, but workgroup-uniform — does not set  >    *in-divergent-conditional*.  Used by compiler-generated stride bounds-  >    checks; not exposed to user code.


---
### DEFUN `%TLC-CHECK-NOT-DIVERGENT`
- **Args**: `(OP-NAME LOCATION)`

  > Signals a clear compile error if (op-name) appears inside a thread-divergent  >    conditional.  Call from load-tile-at / store-tile-at analyzers.  >    NOTE (Endeavor 139): a with-warp-specialization role block ALSO sets *in-divergent-conditional*,  >    but its callers gate this on (not *in-warp-spec-block*) and apply the mode-aware  >    %warp-spec-check-block-only instead — a :block load there is leader-issued and safe.  >    Endeavour 194: the internal sync-workgroup is recorded (%194-note) for loop exits and call sites.


---
### DEFUN `%SHUFFLE-CHECK-NOT-DIVERGENT`
- **Args**: `(OP-NAME LOCATION)`

  > Endeavour 173, D6: a shuffle is a warp collective and every lane must reach it.  >   >    Endeavour 194: the test is *in-lane-divergent* -- whether LANES of one warp may have split.  A  >    branch whole warps take or skip (a warp-uniform condition, or an Endeavour 139 role block, which used  >    to be a special case here) leaves every warp converged, so the shuffle is legal there.  The  >    collective is also recorded (%194-note) for the enclosing loop's exits and for call sites.


---
### DEFUN `%ANALYZE-LET-STAR-REJECTED`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Signals a clear error for `let*`, which is not a Crisp form.  Crisp's LET is already  >    sequential (later bindings see earlier ones) and destructures multiple values, so LET*  >    is redundant; it was previously aliased onto LET in the expression analyzer only, which  >    made it compile forward and fail under --differentiate naming an unrelated operator.


---
### DEFUN `%WARP-SPEC-CHECK-SYNC`
- **Args**: `(BUILTIN-KW NAME-STR LOCATION)`

  > Endeavor 139 (decision B): the sync/fence builtins inside a role block.  A workgroup collective  >    (sync-workgroup, sync-cluster) DEADLOCKS -- only one role's warps reach it -- so it is forbidden;  >    warp-scoped ops (sync-warp, mem-fence) are fine.  Outside a warp-spec block, a BARRIER inside a  >    thread-divergent conditional is refused.  >   >    Endeavour 183 (BUG 082): a FENCE (mem-fence, mem-fence-workgroup) is exempt.  It orders the calling  >    thread's own memory accesses and waits for no one, so there is nothing to deadlock.  >   >    Endeavour 194: two levels.  sync-warp needs only its WARP converged (*in-lane-divergent*); a  >    workgroup barrier needs the whole WORKGROUP (*in-divergent-conditional*, which a warp-uniform  >    condition or a non-uniform loop bound now sets too).  A barrier inside a loop that can exit early is  >    no longer refused HERE: it is recorded (%194-note) and judged when the loop ends, against the  >    uniformity of the loop's exits (%194-judge-loop).


---
### DEFUN `%WARP-SPEC-CHECK-BLOCK-ONLY`
- **Args**: `(OP-NAME MODE LOCATION)`

  > Endeavor 139 (decision B): inside a with-warp-specialization role block, only a :block (TMA,  >    leader-issued) tile op is safe.  A synchronous (no-barrier) or :linear tile op is a WORKGROUP  >    COLLECTIVE — its cooperative copy has all threads participate — so with only one role's warps  >    present it deadlocks.  MODE is the resolved barrier :mode, or NIL for a synchronous op.


---
### DEFUN `ANALYZE-%ELEMENT-OF-CAST-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 186 (BUG 059 fallout): (%element-of-cast TILE VALUE) analyses as (to ELEM VALUE), ELEM  >    being TILE's element type.  Internal: emitted by the load-tile-at expansions for the identity.  >   >    The out-of-bounds fill is an element store, (set! (~ tile ..) ident), and an element holds  >    exactly its own type.  The default identity was the int literal 0: harmless bits for a float  >    tile, but a 4-byte store into each 2-byte slot of a half/bfloat16 tile and half of each 8-byte  >    slot of a double tile.  The identity is a FILL VALUE named by the op, not a value the user  >    computes, so converting it is the op's own semantics rather than an implicit cast.  >   >    TILE is the expansion's let-bound gensym, so analysing it is a pure variable read, whatever  >    the user's destination form was (a symbol, a ring-get, ...).  When no element type can be  >    found VALUE is analysed unchanged, and the element-store check reports any mismatch.


---
### DEFUN `%REFUSE-PER-OPERATION-CACHE`
- **Args**: `(OP-NAME KEY-ARGS LOCATION)`

  > Endeavour 192.  Signal a crisp-compiler-error when KEY-ARGS (a keyword plist) carries :cache.


---
### DEFUN `%196-EXPAND-ASYNC-LOAD-TILE-VEC-FORM`
- **Args**: `(EXPR LOCATION VEC &OPTIONAL STATIC-DIMS)`

  > Endeavour 196.  Like %expand-async-load-tile-at-form, but the LAST tile dimension is walked in  >    chunks of VEC elements (VEC x element-size = 16 bytes), each chunk one (%cp-async-copy-elem tile src 16).  >   >    A uniform run-time test VOK picks the vector nest or the original per-element nest:  >      - source and tile have stride 1 in the last dimension,  >      - every other source / tile stride is a multiple of VEC,  >      - the origin's last coordinate is a multiple of VEC.  >    Each thread's chunk starts at a multiple of VEC within the tile, so together these make every  >    chunk 16-byte aligned on both sides -- ASSUMING the tensors' base addresses (pointer + offsets)  >    are 16-byte aligned, which no Crisp form can test (D-196-8).  >   >    A chunk that is not wholly inside the tile and the source is copied element by element, with the  >    identity for out-of-bounds elements -- the same contract as the scalar path.  >   >    Thread mapping (like the scalar nest): dims 0..n-2 stride by the local work size, the last dim  >    strides by VEC x its local work size, thread lid starting at lid x VEC.  >   >    STATIC-DIMS, when the tile's shape is a compile-time literal (a make-scratch-matrix / -ring binding),  >    replaces the run-time extents~ reads: the chunk walk divides and takes remainders by the tile  >    extents, and a 64-bit divide by a VARIABLE costs dozens of instructions per chunk, where a divide by  >    a literal power of two is a shift.  (A100: the flattened walk on run-time extents made the 1-warp  >    kernel 6.8 -> 9.6 ms.)


---
### DEFUN `%196-STATIC-TILE-DIMS`
- **Args**: `(TILE-FORM RANK)`

  > Endeavour 196.  The compile-time (ROWS COLS) of TILE-FORM -- a scratch-matrix binding or a ring-get of  >    a scratch-matrix ring -- from *mma-scratch-tile-dims* (published by the enclosing LET), or NIL.


---
### DEFUN `%196-CP-ASYNC-VEC-WIDTH`
- **Args**: `(TILE-FORM ENV CONTEXT LOCATION)`

  > Endeavour 196.  Elements per 16-byte cp.async chunk for TILE-FORM's element type (8 for half /  >    bfloat16, 4 for float / int, 2 for double / long, 16 for char), or NIL when the element type is  >    unknown.  Analysing TILE-FORM here is a pure read: it is a variable or a ring-get.


---
### DEFVAR `*217-COUNT-AWAIT*`

  > F-217-2.  T: a :linear ring's await waits for the groups actually committed (count-correct).  NIL: the  >    old static cp.async.wait_group (ring-count - 1) x arrivals -- kept only so a twin build can price it.


---
### DEFVAR `*217-COMMIT-RING*`

  > F-217-2.  Bound by analyze-load-tile-at-expression to the barrier RING symbol of a :linear ring load on  >    PTX while its expansion is analyzed; analyze-%cp-async-commit-expression tags its commit with it.


---
### DEFVAR `*217-COMMIT-RING-OF*`

  > F-217-2.  semantic-cp-async-commit node -> the barrier ring symbol whose stage it closes.


---
### DEFVAR `*217-AWAIT-RING-OF*`

  > F-217-2.  semantic-nvvm-cp-async-wait node -> (RING-SYMBOL ARRIVALS DEPTH) for a :linear ring await.


---
### DEFUN `ANALYZE-LOAD-TILE-AT-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (load-tile-at SRC TILE (ORIGIN...) &key (identity 0) transpose barrier).  >    Rejects placement inside a thread-divergent conditional. If :barrier is provided  >    and target is :ptx, emits semantic-nvvm-cp-async-tile-copy. Otherwise, delegates  >    codegen via %expand-load-tile-at-form.  >    Endeavour 192: a per-operation :cache key is refused (the hint comes from the tensor's type).  >    Endeavour 196: a :linear barrier on PTX without :transpose takes the VECTORIZED cp.async nest  >    (%196-expand-async-load-tile-vec-form, 16-byte chunks); with :transpose the per-element one.  >   >    F-217-2: analyze-load-tile-at-expression (below) marks a :linear ring load's commit.


---
### DEFUN `ANALYZE-LOAD-TILE-AT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > F-217-2 wrapper: a load-tile-at whose :barrier is (ring-get RING i) on a :linear ring, on PTX, binds  >    *217-commit-ring* to RING while the original analyzes it, so the cp.async commit its expansion ends with  >    is counted against RING (see analyze-%cp-async-commit-expression).


---
### DEFUN `%ANALYZE-NVVM-TMA-LOAD-TILE-AT-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 137 (Chapter 1.5, Phase 2) — analyze (load-tile-at SRC TILE (ORIGIN...) :barrier BAR)  >    for a NVIDIA :block barrier into a semantic-nvvm-tma-tile-copy.  Codegen emits one bulk  >    cp.async.bulk.tensor copy issued by an elected leader, tracked by BAR's mbarrier.  We build  >    the dest/source as aref-at-base forms so codegen can reuse the aref element-address machinery  >    for the SLM tile base (addrspace 3) and the source tensor base (addrspace 1, the STAND-IN  >    tensormap pointer).  The ORIGIN coords become the TMA {x,y} tile-box operands (element units).  >   >    Endeavour 159: 16-bit element types are accepted.  ELEM-BYTES feeds only the  >    mbarrier.arrive.expect_tx byte count; the copy is descriptor-driven cp.async.bulk.tensor,  >    whose tensormap encodes f16/bf16 directly.  See the header above for why the cp.async sibling  >    site keeps its 4/8-byte restriction -- there it is a hardware limit, not a table omission.


---
### DEFVAR `*198-TMA-COPY-SPLIT*`

  > Endeavour 198.  TMA tile-copy node -> (:count C :inner E :box-bytes B) when the copy is issued as C  >    boxes E elements wide (a :128b-swizzled tile wider than 128 bytes).  Absent = one copy.


---
### DEFUN `%198-ELEM-BYTES`
- **Args**: `(ELEM)`

  > Endeavour 198.  Bytes of a TMA element type, or NIL.


---
### DEFUN `%198-SWIZZLE-128B-P`
- **Args**: `(SWIZZLE)`

  > Endeavour 198.  True for the :128b swizzle keyword (any package).


---
### DEFUN `%198-TMA-SPLIT`
- **Args**: `(DIMS ELEM-BYTES)`

  > Endeavour 198.  For a :128b-swizzled TMA tile of DIMS whose innermost extent is wider than 128 bytes:  >    (:count C :inner E :box-bytes B), E = 128 / ELEM-BYTES elements per box, C boxes.  NIL when no  >    split is needed.  Refuses an innermost extent that is not a whole number of boxes.


---
### DEFUN `%198-TILE-STATIC-DIMS`
- **Args**: `(TILE-FORM RANK CONTEXT)`

  > Endeavour 198.  TILE-FORM's static dims for the TMA box split: the enclosing let's published dims  >    (%196-static-tile-dims), else *scratch-tile-dims* -- the table resolve-tma-descriptors narrows the  >    descriptor box from, so the copy and the descriptor cannot disagree.  A ring's entry carries the  >    slot count first; the last RANK dims are the tile.


---
### DEFUN `%ANALYZE-NVVM-TMA-LOAD-TILE-AT-MULTICAST`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 152 wrapper: builds the copy node as before, then tags it as a multicast when the  >    enclosing load-tile validated one.  Wrapped rather than copied -- this adds two lines to a  >    45-line analyzer.  >   >    Endeavour 198: %analyze-nvvm-tma-load-tile-at (below) tags a wide :128b load with its box split.


---
### DEFUN `%ANALYZE-NVVM-TMA-LOAD-TILE-AT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 152 wrapper (multicast tag), plus Endeavour 198: a :128b load of a tile wider than 128  >    bytes is tagged with its box split, which codegen issues as one copy per box.  >    Endeavour 217: its destination must not be a swizzled tile (a compiler bug, never silent).


---
### DEFUN `%EXPAND-SPIRV-ASYNC-LOAD-TILE-AT-FORM`
- **Args**: `(EXPR LOCATION)`

  > Endeavor 136 (Chapter 1, SPV) — async load-tile-at via OpGroupAsyncCopy.  >    Rank 1: one collective (%spirv-async-copy <tile[0]> <src[ORIGIN]> <tile-length> BAR)  >    of the whole contiguous run.  Rank 2 (M x N tile from a strided source): a runtime  >    (dotimes (r M) (%spirv-async-copy <tile[r,0]> <src[ORIGIN0+r,ORIGIN1]> N BAR)) — one  >    OpGroupAsyncCopy PER ROW, each copying N contiguous elements, its event chained  >    through the barrier's spirv.Event slot.  The matching await lowers to OpGroupWaitEvents.


---
### DEFUN `ANALYZE-%SPIRV-ASYNC-COPY-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%spirv-async-copy <dst-aref> <src-aref> <num> BARRIER) — one collective  >    OpGroupAsyncCopy.  dst/src are aref forms (codegen reuses their element-address 3rd  >    value); num is the element count; BARRIER carries the chained spirv.Event slot.


---
### DEFUN `ANALYZE-%CP-ASYNC-COPY-ELEM-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%cp-async-copy-elem <dst-aref> <src-aref> [BYTES]) — one non-blocking cp.async,  >    dst (SLM) <- src (global).  Both operands are aref forms; codegen grabs each element's address  >    (the aref's 3rd return value) and emits cp.async.ca.shared.global.  >   >    Endeavour 196: optional BYTES (4, 8 or 16) copies that many bytes starting at the element -- the  >    vectorized load-tile passes 16 for a whole chunk.  BYTES must be a multiple of the element size.  >    Without BYTES an element under 4 bytes (half, bfloat16, char ...) cannot be a cp.async at all, so it  >    is analysed as the SYNCHRONOUS copy (set! dst src): the per-element fallback of a 16-bit tile stays  >    correct instead of being refused.


---
### DEFUN `ANALYZE-%CP-ASYNC-COMMIT-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%cp-async-commit) — emits cp.async.commit_group.  >   >    F-217-2: analyze-%cp-async-commit-expression (below) tags the node with its ring.


---
### DEFUN `ANALYZE-%CP-ASYNC-COMMIT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%cp-async-commit) -- emits cp.async.commit_group.  >    F-217-2: inside a :linear ring load (*217-commit-ring* bound) the node is tagged with the ring, so its  >    codegen also counts the group on the ring's pending counter.


---
### DEFUN `ANALYZE-STORE-TILE-AT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (store-tile-at TILE DEST (ORIGIN...) &key transformF transpose).  >    Rejects placement inside a thread-divergent conditional, then delegates  >    codegen via %expand-store-tile-at-form.  >    Endeavour 192: a per-operation :cache key is refused (the hint comes from the tensor's type).


---
### DEFUN `ANALYZE-AWAIT-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Emits semantic-nvvm-cp-async-wait on :ptx; no-op fallback elsewhere.  >    Endeavor 139: for a warp-spec ring (has :initial-state) the :phase is  >    (initial-phase ring-count) so codegen can inject the flipping parity.  >    BUG 156: the :phase is (initial-phase ring-count ring-base-node) for a (ring-get RING i) barrier,  >    so codegen can recover the slot and keep one phase bit per slot.  A ring of more than 32 slots  >    is refused (the bits live in one i32).  >   >    Endeavour 196: analyze-await-expression (below) adds the workgroup barrier after a cp.async wait.


---
### DEFUN `%217-TAG-RING-AWAIT`
- **Args**: `(EXPR NODE)`

  > F-217-2: NODE, the analyzed (await BARRIER) EXPR.  A cp.async await on (ring-get RING i) of a :linear ring with depth > 0, outside a  >    warp-specialized block, is tagged (RING ARRIVALS DEPTH) so codegen emits the count-correct wait.


---
### DEFUN `ANALYZE-AWAIT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 196 wrapper: a cp.async await (a :linear barrier on PTX) outside a warp-specialized block  >    becomes wait_group + sync-workgroup, so every thread sees every thread's copies.  See D-196-11.  >    F-217-2: a :linear ring's await is tagged for the count-correct wait (%217-tag-ring-await).


---
### DEFUN `%IF-MISSING-ELSE-IS-FALSE-P`
- **Args**: `(EXPR THEN-NODE)`

  > BUG 092.  True when the IF form EXPR has no else, or a NIL else, and its THEN branch THEN-NODE  >    produces a scalar value that a false 0 can unify with.  In CL, (if x y) means (if x y nil):  >    the false path has a value, and it is false.  Crisp analyzed a missing else as NO branch, so the  >    false path never stored the IF's result -- and CL's AND expands to exactly (IF X Y), so every  >    (and X Y) used as a value read an uninitialised slot on the X-false path.  -O3 then deleted X  >    outright, or (in the tile bounds checks) turned the path into an llvm.assume with no store.  >   >    Deliberately narrow:  >      * a void THEN (a statement IF, e.g. a SET! body) is unchanged -- there is no value to supply;  >      * a THEN whose type cannot promote with int (struct, tensor, ...) is unchanged, since a 0  >        else would be a type error; ensure-branch-compatibility keeps its old void-branch rule.  >    The int 0 literal is promoted to THEN's type by ensure-branch-compatibility, the same path any  >    mixed-type IF takes.


---
### DEFUN `ANALYZE-IF-EXPRESSION-IMPL`
- **Args**: `(EXPR ENV CONTEXT LOCATION &KEY ENFORCE-CONSTANT)`

  > Analyzes (if c then [else]).  Endeavour 219: a literal NIL condition is FALSE (BUG 165 -- macros  >    produce it); a float condition is refused (D-219-2 / BUG 164); a missing/NIL else of a bool THEN is  >    a bool false, so CL's (and p q) = (if p q nil) over bools stays bool.


---
### DEFUN `ANALYZE-IF-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-IF+-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Strictly checks that the condition is workgroup-uniform at compile time.  >    If unknown, prompts for a declare uniform.


---
### DEFUN `ANALYZE-STATIC-IF-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-WHEN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-WHEN+-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-UNLESS-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-UNLESS+-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `%STRIP-EXECUTION-CONTEXT-DECLARES`
- **Args**: `(BODY-FORMS)`

  > Strips leading (declare ...) forms from BODY-FORMS.  >    Returns (values remaining-body all-decl-specs).  >    Uses string-equal matching so package of 'declare doesn't matter.


---
### DEFUN `%CHECK-CONTEXT-DECLARATIONS`
- **Args**: `(DECL-SPECS LOCATION)`

  > Checks DECL-SPECS for (grid-level) and (workgroup-level) declarations.  >    Enforces that:  >    - (grid-level) requires *in-dispatch-context* and cannot be nested.  >    - (workgroup-level) cannot be nested inside another workgroup-level context.  >    - (unroll ...) is refused (endeavour 180): it belongs to a loop body, and a let used to drop it  >      silently.  >    Returns (values has-grid-level has-workgroup-level).


---
### DEFUN `%REFUSE-MISPLACED-UNROLL`
- **Args**: `(LOCATION)`

  > Endeavour 180.  The error for a (declare (unroll ...)) anywhere but the head of a loop body.


---
### DEFUN `ANALYZE-DECLARE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 180.  A (declare ...) analyzed as an expression is out of place: declarations are  >    taken off the head of a let, a function or a loop body before the body is analyzed.  An  >    unroll declaration gets its own message; any other is the unsupported form it always was.


---
### DEFVAR `*TO-UNIFORM-ALLOWED*`

  > T only while analyzing a let-binding initializer that is itself a direct  >    to-warp-uniform / to-workgroup-uniform form.


---
### DEFUN `%TO-UNIFORM-FORM-P`
- **Args**: `(FORM)`

  > T if FORM is a direct (to-warp-uniform ...) or (to-workgroup-uniform ...).


---
### DEFVAR `*217-SWIZZLE*`

  > Endeavour 217.  NIL turns the compiler-owned swizzle of ldmatrix scratch tiles off (twin builds).


---
### DEFVAR `*217-SWIZZLED-NAMES*`

  > Endeavour 217.  ((SYM . S) ...): the scratch bindings (and their LET aliases) in scope whose tiles are  >    XOR-swizzled with shift S.  Bound by analyze-let-with-tile-explosion (decisions) and  >    analyze-let-expression (aliases).


---
### DEFVAR `*217-NODE-SHIFT*`

  > Endeavour 217.  semantic node -> S: an aref's array node, or an ldmatrix hw-op, that addresses a  >    swizzled tile.


---
### DEFVAR `*217-SHIFT*`

  > Endeavour 217.  Bound around an ldmatrix hw-op's codegen: its S, or NIL.


---
### DEFUN `ANALYZE-LET-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `(let ...)` expression.  >    Extended (091): strips leading declare forms from the body, checks for  >    (grid-level) and (workgroup-level) declarations, and enforces nesting rules.  >    Extended (120): propagates each binding's uniformity from its init.  >    Endeavour 194 (D-194-15): tracks which bindings hold the local thread index (*194-lane-index-names*)  >    for the body.  Sequential, like the let: a binding sees the ones before it, and rebinding a name  >    shadows an outer index of that name.  >   >    Endeavour 217: analyze-let-expression (below) carries swizzled tile names through aliases.


---
### DEFUN `ANALYZE-LET-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 217 wrapper around the let analyzer: a binding whose init is a swizzled tile (or a ring-get  >    of a swizzled ring) is swizzled too, for the body; rebinding a swizzled name to anything else hides it.  >    Sequential, like the let.


---
### DEFUN `ANALYZE-PROGN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `(progn ...)` expression.  >    Extended (091): strips leading declare forms, checks for  >    (grid-level) and (workgroup-level) declarations, and enforces nesting rules.


---
### DEFUN `ANALYZE-WITH-PRECISION-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 126 (pass 5): analyzes (with-precision (KEY) body...), KEY = fast|ieee.  >    Produces a semantic-with-precision node carrying the region MODE + body nodes; its  >    codegen scopes *math-precision* over just the body (respecting the --force lock).  >    The region's value is the last body form's value (like progn). KEY may be written  >    parenthesised — (with-precision (ieee) ...) — or bare.


---
### DEFUN `ANALYZE-RETURN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `(return ...)` expression.  >    FIX: A 1-element list whose sole element is a symbol (e.g. (INDEX-T)) is always  >    treated as a return-types list, not a parameterized type. This mirrors the fix  >    in validate-return-types.  >    Endeavour 194 (D3): also records the uniformity of what this (return ...) returns -- its values  >    joined with the scope it runs in -- in the function's summary.


---
### DEFUN `ANALYZE-FUNCTION-LITERAL`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (function x) or #'(...)


---
### DEFUN `ANALYZE-FUNCALL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (funcall f args...) form.


---
### DEFUN `ANALYZE-QUOTE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-SIZEOF-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-COMPILER-NO-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (compiler-no-op) form, which results in a void literal.  >    Used by compile-time macros (c-t-assert, c-t-output) to emit no code.


---
### DEFUN `ANALYZE-NESTED-DEF-FUNCTION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a nested `(def-function ...)` expression (e.g. from a template).


---
### DEFUN `ANALYZE-TEMPLATE-INSTANTIATION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `(template-instantiation ...)` form, allowing nested def-functions.


---
### DEFUN `ANALYZE-EVAL-WHEN`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (eval-when ...) forms by ignoring them in the runtime IR.  >    Side effects (like struct registration) should have already occurred during macro expansion.


---
### DEFUN `ANALYZE-IS-SET-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (is-set? var). Returns 1 (true) if var is bound in env, 0 (false) otherwise.


---
### DEFUN `ANALYZE-LENGTH-TILDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (length~ arr).  >    For (array T N): returns compile-time constant N as ulong literal.  >    For tensor/vector/matrix types: dispatches to the runtime length~ accessor.  >    Endeavour 222: so does a soa-vector (its record's length field, in elements).  >    Signals crisp-compiler-error if argument is none of the above.


---
### DEFUN `%DECLARATION-SPEC-NAMED-P`
- **Args**: `(SPEC NAME)`

  > Endeavour 180.  T when SPEC, one spec of a (declare ...) form, is a list headed by a symbol  >    named NAME (compared by name, so the reading package does not matter).


---
### DEFUN `%PARSE-UNROLL-SPEC`
- **Args**: `(SPEC HEAD LOCATION)`

  > Endeavour 180.  Parses one (unroll V) declaration SPEC on the loop headed HEAD.  V is a positive  >    integer literal (unroll by V), t (unroll fully) or nil (never unroll).  Returns (:count V),  >    (:full) or (:disable); anything else is a compile error.


---
### DEFUN `%SPLIT-LOOP-BODY-DECLARATIONS`
- **Args**: `(BODY-FORMS HEAD LOCATION)`

  > Endeavour 180.  Splits the leading (declare ...) forms off a counted loop's BODY-FORMS.  A loop  >    body accepts ONE declaration: (unroll V) -- or (%unroll-default VEC), which only  >    loop-vector-stride's expansion writes.  Any other declaration, or a second unroll, is a compile  >    error naming the loop HEAD.  Returns (values remaining-body spec), where spec is NIL (none),  >    (:count N), (:full), (:disable) or (:stream VEC-FORM).


---
### DEFUN `%LOOP-TRIP-COUNT-CONSTANT-P`
- **Args**: `(NODE)`

  > Endeavour 180.  T when every operand of the counted loop NODE (a semantic-dotimes or  >    semantic-loop-variant) is a literal, so its trip count is known at compile time.


---
### DEFUN `%STREAM-ELEMENT-BYTES`
- **Args**: `(VEC-FORM ENV CONTEXT LOCATION)`

  > Endeavour 180.  The size in bytes of VEC-FORM's element type, or NIL when it is not a  >    registered scalar type (a struct element, say).  Used for loop-vector-stride's stream default;  >    never an error -- an unknown size only means no default.


---
### DEFUN `%RESOLVE-UNROLL-SPEC`
- **Args**: `(SPEC NODE HEAD ENV CONTEXT LOCATION)`

  > Endeavour 180.  Turns the parsed SPEC of the loop NODE into what the node keeps: checks that  >    (unroll t) has a constant trip count, and sizes the stream default from the vector's element  >    type -- (:stream VEC-FORM) becomes (:stream BYTES), or NIL when the size is unknown.


---
### DEFUN `%ANALYZE-LOOP-WITH-UNROLL`
- **Args**: `(ANALYZER EXPR ENV CONTEXT LOCATION)`

  > Endeavour 180.  Runs the counted-loop ANALYZER on EXPR with its body's leading declarations  >    stripped, then records the unroll request on the node it returns.  The loop's own analysis  >    never sees a declaration.  >    Endeavour 184: every dotimes-family loop comes through here, so this is also where  >    return-from-loop learns which loop it is in.  >      D2 -- a + loop whose own body exits early is refused: a + loop promises a uniform trip count.  >    Endeavour 194: D4 is now judged AFTER the body (%194-judge-loop), against the uniformity of the  >    loop's exits, which only the analysis of the body can tell.  The body runs with a fresh  >    %194-loop-record; what it recorded also goes to the enclosing loop, which an exit of its own would  >    strand before this whole loop.


---
### DEFUN `%RFL-HEAD-NAME`
- **Args**: `(FORM)`

  > The SYMBOL-NAME of FORM's head when FORM is a cons headed by a symbol, else NIL.  Endeavour 184.


---
### DEFUN `%RFL-FREE-IN-FORMS-P`
- **Args**: `(FORMS)`

  > Endeavour 184: T when the SURFACE forms FORMS contain a (return-from-loop) that belongs to the loop  >    whose body they are -- one not inside a nested dotimes-family loop, which would own it instead.  >    Lexical, like the construct: it does not look inside called functions.  Quoted data is skipped.


---
### DEFUN `%RFL-PLUS-LOOP-P`
- **Args**: `(EXPR)`

  > T when EXPR is headed by a + loop (dotimes+, dec-times+, ...).  Endeavour 184 D2.


---
### DEFUN `ANALYZE-RETURN-FROM-LOOP-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (return-from-loop).  Endeavour 184 D1-D3: legal only in the body of a dotimes or a non-+  >    172 variant, lexically.  Returns a semantic-return-from-loop node (type void).  >    Endeavour 194: records the exit's uniformity -- the lowest condition between it and its loop  >    (*194-loop-level*) -- for %194-judge-loop.


---
### DEFUN `%RFL-WRAP-STRIDE-ANALYZER`
- **Args**: `(NAME ANALYZER)`

  > Endeavour 184 D3: wraps the analyser of the stride loop NAME so that a return-from-loop belonging to  >    it is refused.  A stride loop expands into a hidden dotimes; without this, return-from-loop would  >    silently leave that hidden loop.


---
### DEFUN `ANALYZE-DOTIMES-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (dotimes (var limit [stride]) body...).  >    VAR is bound as the limit's type (int, ulong, etc.) in the body.  >    STRIDE is optional; defaults to literal 1 of the limit's type.  >    Endeavour 180: a leading (declare (unroll ...)) in the body is the loop's unroll request.  >    Returns a semantic-dotimes node (type void).


---
### DEFUN `%ANALYZE-DOTIMES-CORE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (dotimes (var limit [stride]) body...).  >    VAR is bound as the limit's type (int, ulong, etc.) in the body.  >    STRIDE is optional; defaults to literal 1 of the limit's type.  >    Returns a semantic-dotimes node (type void).  >    Endeavour 180: the CORE of analyze-dotimes-expression -- called with the body's leading declarations already  >    stripped by %analyze-loop-with-unroll, which records the unroll request on the node.


---
### DEFUN `ANALYZE-DOTIMES+-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Strictly checks that the limit (and stride) are workgroup-uniform.


---
### DEFPARAMETER `*LOOP-VARIANT-SPECS*`

  > Endeavour 172: per-head lowering kind and operand roles.  The + variant of each head  >    shares its entry (the trailing + is stripped before lookup).


---
### DEFUN `%LOOP-VARIANT-ROLE-NAME`
- **Args**: `(ROLE)`

  > Display name of a loop-variant operand role: N, init, stride or factor.


---
### DEFUN `%LOOP-VARIANT-USAGE`
- **Args**: `(HEAD-NAME ROLES)`

  > The usage text for a loop-variant head, e.g. (dec-times (i N [stride]) body...).


---
### DEFUN `%ANALYZE-LOOP-VARIANT-OPERAND`
- **Args**: `(FORM ROLE HEAD-NAME ENV CONTEXT LOCATION)`

  > Analyzes one loop-variant operand and enforces D2 and the literal half of D3.  >    A non-negative integer literal becomes a ulong literal node; a negative literal, a signed  >    or a float operand is an error.  Literal gates: init and stride must be greater than 0,  >    factor greater than 1.  Returns the analyzed node.


---
### DEFUN `ANALYZE-LOOP-VARIANT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a dotimes-family variant (dec-times, do-times-by-doubling, ... and the + forms;  >    endeavour 172).  Endeavour 180: a leading (declare (unroll ...)) in the body is the loop's  >    unroll request.  Returns a semantic-loop-variant.


---
### DEFUN `%ANALYZE-LOOP-VARIANT-CORE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes every dotimes variant and its + form (endeavour 172):  >      (dec-times            (i N [stride]) body...)    i = ((N-1)/s)*s ... 0, the exact reverse of dotimes  >      (dec-times-by-half    (i N) body...)             i = N, N/2, ... 1  >      (dec-times-by-factor  (i N factor) body...)      i = N, N/f, ... >= 1  >      (do-times-by-doubling (i init N) body...)        i = init, 2*init, ... <= N  >      (do-times-by-multiply (i init N factor) body...) i = init, init*f, ... <= N  >      (do-power-step        (i N) body...)             i = 1, 2, 4, ... < N  >      (dec-power-step       (i N) body...)             i = largest power of 2 below N, ... 1  >    Operands must be unsigned (D2); literal gates per D3.  A + form requires every operand to  >    be provably uniform (D5).  The loop variable takes N's type and the combined uniformity of  >    all operands.  Returns a semantic-loop-variant.  >    Endeavour 180: the CORE of analyze-loop-variant-expression -- called with the body's leading declarations already  >    stripped by %analyze-loop-with-unroll, which records the unroll request on the node.


---
### DEFUN `REGISTER-LOOP-VARIANT-ANALYZERS`

  > Endeavour 172: registers analyze-loop-variant-expression for every dotimes variant and its  >    + form, under BOTH :crisp-language and :crisp.compiler (as dotimes is).  Called from  >    register-control-analyzers, so it survives initialize-compiler's clrhash.


---
### DEFUN `ANALYZE-WHILE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (while condition body...).  >    Returns a semantic-while node (type void).


---
### DEFUN `ANALYZE-UNIFORMITY-STATE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-PROVABLY-UNIFORM?`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-PROVABLY-DIVERGENT?`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-TO-WORKGROUP-UNIFORM`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (to-workgroup-uniform X), legal only as a let initializer.  >    Endeavour 194 (F7): it BROADCASTS -- local thread 0's X reaches every thread through workgroup memory  >    and a barrier -- so it is a barrier: refused where only some threads arrive, and recorded for loop  >    exits and call sites like one.


---
### DEFUN `ANALYZE-TO-WARP-UNIFORM`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (to-warp-uniform X), legal only as a let initializer.  >    Endeavour 194 (F7): it BROADCASTS lane 0's X to its warp with a shuffle, so it is a warp collective:  >    refused where lanes of a warp may have split, and recorded like one.


---
### DEFUN `%BUILD-EXACT-ITER-COUNT-FORM`
- **Args**: `(START-SYM STRIDE-SYM LEN-SYM CL-PKG)`

  > Returns an expression that computes the exact iteration count for a  >    grid-stride loop starting at START-SYM and stepping by STRIDE-SYM,  >    visiting only positions < LEN-SYM.  All three symbols name ULONG values.  >   >    Formula:  >      iters = (start >= len) ? 0  >                             : 1 + (len - 1 - start) / stride  >   >    The outer (>= start len) guard short-circuits the (len - 1 - start)  >    ulong underflow when start >= len or len = 0.


---
### DEFUN `%EXPAND-TENSOR-STRIDE-FORM`
- **Args**: `(EXPR CT LOCATION)`

  > Pure expansion of (tensor-stride T [LAYOUT-TAG] (BINDINGS...) BODY...).  >    CT must be :last or :first (already resolved by caller).  Returns the  >    expanded let+dotimes tree.  Validates form shape only — strict-tag vs  >    CT agreement and tensor-arity checks are the caller's job.  >   >    New shape: exact-iter-count + simple dotimes (no per-iter bounds check).


---
### DEFUN `%EXPAND-GRID-STRIDE-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (grid-stride (SIZE-LIST) (BINDINGS) BODY...).  No type  >    info needed — grid-stride is always rightmost-binding-gets-warp.  >   >    New shape: exact-iter-count + simple dotimes (no per-iter bounds check).


---
### DEFUN `%EXPAND-LOOP-VECTOR-STRIDE-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (loop-vector-stride VEC (VAR) BODY...).  >    Refactored to use %build-exact-iter-count-form for consistency with  >    the rest of Group A.  Same behaviour as the earlier rewrite — single  >    counter dotimes, body runs unconditionally.  >    Endeavour 180: leading (declare ...) forms of BODY belong to the LOOP, so they move to the head  >    of the dotimes body, where (declare (unroll ...)) is understood.  With no unroll declaration the  >    dotimes gets (declare (%unroll-default VEC)) -- the stream default, sized by VEC's element type  >    when the dotimes is analyzed.  (unroll t) is refused here: the trip count depends on the  >    vector's length and the grid, so it is never a compile-time constant.  >    Endeavour 182: marks the function being analyzed as containing a stream loop (*stream-functions*),  >    which is what gives it the hardware profile's :stream-occupancy-target.


---
### DEFUN `ANALYZE-LOOP-VECTOR-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (loop-vector-stride VEC (VAR) BODY...).  Delegates to  >    %expand-loop-vector-stride-form.


---
### DEFUN `%TS-BUILD-DECODE-BINDINGS`
- **Args**: `(FLAT-SYM BINDING-SYMS STRIDE-SYMS CT)`

  > Builds the let* binding list that decodes FLAT-SYM into BINDING-SYMS using  >    STRIDE-SYMS (per-iteration-strides for each dim, length N or N-1) under  >    contiguous-term CT (:last or :first).  >   >    For CT :last:  i0 = flat/s0; rem1 = flat - i0*s0; i1 = rem1/s1; ...; i_{N-1} = rem_{N-1}  >    For CT :first: i_{N-1} = flat/s_{N-1}; rem1 = flat - i_{N-1}*s_{N-1}; ...; i_0 = rem_{N-1}


---
### DEFUN `%TS-BUILD-STRIDE-BINDINGS`
- **Args**: `(EXTENTS-SYMS CT)`

  > Returns a list of (stride-sym stride-form) bindings for the per-iteration  >    strides, in dim-index order (s_0 .. s_{N-2}).  For N=1, returns NIL.  >   >    For CT :last:  s_k = product(E_{k+1} .. E_{N-1})  >    For CT :first: s_k = product(E_0     .. E_{k-1})  but iteration uses these  >                   in reverse, so we build s_{N-1} .. s_1 instead.  >    Returned bindings have the same indexing convention as %ts-build-decode-bindings.


---
### DEFUN `%TS-CANONICALIZE-TENSOR-TYPE`
- **Args**: `(RAW-TYPE)`

  > Resolves RAW-TYPE down to the canonical 6-tuple (TENSOR elem N addr aln ct).  >    Mirrors %083-require-2d-tensor's normalisation but is arity-agnostic.  >    Returns the 6-tuple, or NIL when RAW-TYPE isn't a tensor.


---
### DEFUN `%TS-LAYOUT-TAG-TO-CT`
- **Args**: `(TAG N LOCATION)`

  > Maps a strict layout-tag to its effective contiguous-term (:last or :first).  >    Validates the tag and (for :row-major / :col-major) the 2D restriction.


---
### DEFUN `ANALYZE-TENSOR-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (tensor-stride T [LAYOUT-TAG] (BINDINGS...) BODY...).  >    Delegates expansion to %expand-tensor-stride-form (shared with the AD  >    pre-pass).  Env-based CT resolution: pre-analyzes the tensor form to  >    read its static type.


---
### DEFUN `ANALYZE-GRID-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (grid-stride (SIZE-LIST) (BINDINGS) BODY...).  Delegates to  >    %expand-grid-stride-form.


---
### DEFVAR `*KERNEL-INFERRED-TILE-SHAPES*`

  > Maps kernel name symbol -> the tile-shape this pass inferred from its tile-stride form.  >    Lets us tell an inference/inference conflict (two tile-stride forms of different shape in  >    one kernel) apart from a declaration/body conflict, so the warning can say which it is.


---
### DEFUN `%TS-NORMALIZE-DERIVE-FROM`
- **Args**: `(DERIVE)`

  > Strip a (quote ...) wrapper from a :derive-from value — the docs show both  >    `:derive-from (width height)` and `:derive-from '(width height)`.


---
### DEFUN `%TS-DERIVE-FROM-AGREES-P`
- **Args**: `(DERIVE TENSOR-FORM TILE-SPEC)`

  > True when a tile grid built from TILE-SPEC describes the same iteration space the kernel  >    declared with :derive-from.  A tensor :derive-from must name the very tensor being strided;  >    a scalar list must have the same rank as the tile spec.


---
### DEFUN `%TS-MAYBE-INFER-TILE-SHAPE`
- **Args**: `(TENSOR-FORM TILE-SPEC TILE-SPEC-KIND)`

  > Enrich the current kernel's dispatch declaration with an inferred :tile-shape.  >   >    Writes into *kernel-dispatch-declarations*, which is what both the metacrisp writer  >    (src/metadata.lisp) and the MMA analyzers already read — so the inferred value reaches the  >    hoist backends with no change to either.  Silent no-op unless every condition in the header  >    comment holds.


---
### DEFUN `%TILE-STRIDE-PARSE`
- **Args**: `(EXPR)`

  > Returns (values strict-p layout-tag tile-spec tile-spec-kind bindings body-forms tensor-form)  >    for a tile-stride EXPR.  TILE-SPEC-KIND is one of :size-list or :tile-tensor.  >    Form-shape validation only — does not check arity vs tensor.  >   >    Endeavor 143: also infers :tile-shape into the kernel's dispatch declaration when the user  >    did not write one (see %ts-maybe-infer-tile-shape).  Parsing is unchanged.


---
### DEFUN `%EXPAND-HW-WORKGROUP-IDX-FORM`
- **Args**: `(TENSOR-FORM BINDINGS BODY-FORMS LOCATION)`

  > Outer-loop expansion for hardware-stride :workgroup-idx.  Phase 1b:  >    pre-walks the body to rewrite bare load-tile / store-tile into their  >    -coords forms using the bindings as the origin.


---
### DEFUN `%EXPAND-HW-WARP-IDX-FORM`
- **Args**: `(TENSOR-FORM BINDINGS BODY-FORMS LOCATION)`

  > Outer-loop expansion for hardware-stride :warp-idx.  Always 1D.  >    Bare load-tile / store-tile inside :warp-idx remain a compile error.  >   >    New shape: exact-iter-count + simple dotimes (no per-iter bounds check).  >    Loop start  = mywarp * ws         (warp-uniform within a warp)  >    Loop stride = ws * numwarps       (warp-uniform across the device)  >    Loop var    = start + k * stride.


---
### DEFUN `%EXPAND-TILE-STRIDE-SWIZZLED`
- **Args**: `(TENSOR-FORM BINDINGS BODY-FORMS TS-SYMS TILE-SIZE-EXPR-FN
              STRIP-WIDTH LOCATION)`

  > Endeavor 144 Phase 1: the GROUPED (column-strip) rank-2 tile-stride expansion.  >   >    Replaces the per-axis nest with ONE grid-strided loop over the flat tile index, then  >    delinearizes through a STRIP-WIDTH-wide column strip.  See the header block for the mapping  >    and its bijectivity argument; because the map is a bijection over [0, nt_rows*nt_cols) and  >    the loop grid-strides that flat range, coverage is exactly preserved for ANY grid size —  >    including an oversubscribed or under-dispatched one, where a naive 'swizzle the per-axis  >    start' would double-visit or miss tiles.


---
### DEFUN `%TS-PERSISTENT-GRID-P`

  > Endeavour 209 (F-209-3): true when the kernel being compiled declares a FIXED 1-D global  >    size, (global-size :set-to N) with N an integer -- the persistent shape, launched as one  >    row of workgroups.  Read from *kernel-dispatch-declarations*, as %ts-maybe-infer-tile-shape  >    reads it.


---
### DEFUN `%EXPAND-TILE-STRIDE-FORM`
- **Args**: `(EXPR CT LOCATION)`

  > Pure expansion of (tile-stride T [LAYOUT-TAG] <TILE-SPEC> (BINDINGS) BODY...).  >    Outer loop over tile origins, workgroup-strided.  Phase 1b: pre-walks the  >    body to rewrite bare load-tile / store-tile into their -coords forms using  >    the tile-stride's binding syms as the origin.  >   >    Endeavor 144 Phase 1: when the visit order should be GROUPED (rank 2, compile-time tile  >    size-list, an active profile with :l2-cache-size — see %tile-visit-strip-width), emit the  >    L2-aware column-strip walk instead.  Everything else takes the original linear expansion  >    completely unchanged.  >   >    Endeavour 209 (F-209-3): a rank-2 compile-time tile-stride in a kernel that declares a FIXED  >    1-D global size (%ts-persistent-grid-p) also takes the column-strip walk -- at the measured  >    strip width when the profile has one, else 1 (one tile column at a time) -- because the  >    per-axis walk hands every tile column to the single y group.  A rank-3 tile-stride there  >    keeps the per-axis walk and is warned about.


---
### DEFUN `%TILE-VISIT-LOG-DECISION`
- **Args**: `(N TILE-SPEC-KIND TILE-SPEC STRIP-WIDTH)`

  > Report the tile visit-order decision for one tile-stride expansion.


---
### DEFUN `ANALYZE-TILE-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (tile-stride T [LAYOUT-TAG] <TILE-SPEC> (BINDINGS) BODY...).  >    Validates tensor-arity-vs-bindings and tile-arity-vs-bindings, then  >    delegates codegen via %expand-tile-stride-form.  >    Endeavor 152: publishes BINDINGS as *ts-grid-bindings* so a load-tile in the body can  >    test whether its coordinates vary along a clustered axis.


---
### DEFUN `%HARDWARE-STRIDE-PARSE`
- **Args**: `(EXPR)`

  > Returns (values strict-p layout-tag hw-tag bindings body-forms tensor-form)  >    for a hardware-stride EXPR.  Form-shape validation only — does not check  >    arity vs tensor.


---
### DEFUN `%EXPAND-WORKGROUP-STRIDED-OUTER-LOOP-WITH-TS-SYMS`
- **Args**: `(TENSOR-FORM N BINDINGS BODY-FORMS TS-SYMS TILE-SIZE-EXPR-FN
              LOCATION)`

  > Workgroup-strided outer loop over TILE-IDs.  Per-workgroup exact iter count per dim —  >    body runs unconditionally, with each binding bound to a tile-ID (0-based chunk index),  >    grid-strided by the number of workgroups.


---
### DEFUN `%EXPAND-HARDWARE-STRIDE-FORM`
- **Args**: `(EXPR CT LOCATION)`

  > Pure expansion of (hardware-stride T [LAYOUT-TAG] <HW-TAG> (BINDINGS) BODY...).  >   >    :workgroup-idx — N-dim outer loop with chunk-size = (get-local-size k)  >                     per dim.  Shares structure with tile-stride; body runs  >                     once per workgroup per chunk.  >    :warp-idx       — 1D outer loop with chunk-size = warp width (currently  >                      hardcoded to 32 as a placeholder for (get-warp-size)).  >                      Body runs once per warp per chunk.  Iteration is  >                      warp-strided over the flattened global execution space.


---
### DEFUN `ANALYZE-HARDWARE-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (hardware-stride T [LAYOUT-TAG] <HW-TAG> (BINDINGS) BODY...).  >    Validates arity (:warp-idx must be 1 binding, :workgroup-idx must match  >    tensor arity) and delegates codegen via %expand-hardware-stride-form.


---
### DEFUN `%WORKGROUP-STRIDE-PARSE`
- **Args**: `(EXPR)`

  > Returns (values bindings body-forms tensor-form) for a workgroup-stride EXPR.  >    Form-shape validation only — does not check tensor arity vs bindings arity.


---
### DEFUN `%EXPAND-WORKGROUP-STRIDE-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (workgroup-stride T (BINDINGS) BODY...).  N-dim nested  >    per-thread cooperative loop.  Each dim's iter count is computed up  >    front (per thread) so the inner dotimes is a single-counter, body-  >    unconditional loop the unroller can attack.


---
### DEFUN `ANALYZE-WORKGROUP-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (workgroup-stride T (BINDINGS) BODY...).  Validates arity-vs-tensor  >    then delegates codegen via %expand-workgroup-stride-form.


---
### DEFUN `%EXPAND-LOAD-TILE-AT-BWD-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (%load-tile-at-bwd SRC-ADJ TILE-ADJ (ORIGIN...) &key transpose).  >    Cooperative scatter-add via atomic-add!.


---
### DEFUN `%EXPAND-STORE-TILE-AT-BWD-FORM`
- **Args**: `(EXPR LOCATION)`

  > Pure expansion of (%store-tile-at-bwd TILE-ADJ DEST-ADJ (ORIGIN...) &key transpose).  >    Cooperative non-atomic accumulate into local tile_adj.  Barriers before  >    and after so prior tile_adj writes are visible and subsequent ones see  >    the result.


---
### DEFUN `ANALYZE-%LOAD-TILE-AT-BWD-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for compiler-internal %load-tile-at-bwd.


---
### DEFUN `ANALYZE-%STORE-TILE-AT-BWD-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for compiler-internal %store-tile-at-bwd.


---
### DEFUN `%REWRITE-BARE-TILE-IN-FORM`
- **Args**: `(FORM ORIGIN-BINDING-SYMS CL-PKG)`

---
### DEFUN `%DETECT-BARE-LOAD-STORE-TILE-IN-FORM`
- **Args**: `(FORM PATH)`

---
### DEFUN `ANALYZE-LOAD-TILE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 152: validates a `:multicast` assertion against the kernel's cluster shape and the  >    enclosing tile-stride's axis bindings, then delegates to load-tile-at.  >   >    Step 10a: what gets published to the TMA analyzer is now the multicast AXIS PLAN, not the  >    raw cluster dims -- codegen needs to know WHICH axes form the group, since in an N-D cluster  >    the group is a slice rather than the whole cluster.


---
### DEFUN `ANALYZE-STORE-TILE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-LOAD-LOCAL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (load-local global-tensor scratch-tensor &key identity barrier).


---
### DEFUN `ANALYZE-STORE-GLOBAL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (store-global scratch-tensor global-tensor &key (transformF #'identityF) barrier).


---
### DEFUN `%PARSE-ASYNC-BARRIER-KEYS`
- **Args**: `(EXPR LOCATION)`

  > Parse (make-async-barrier &key mode) -> barrier-mode.  >   >    Step 10c: :mode :cluster accepts an N-D cluster; arrivals are cluster-wide (see below).  >   >    Endeavor 152: `:cluster` is accepted, gated, and then RETURNED AS :block — a cluster barrier  >    is a workgroup-local mbarrier that peers may additionally arrive on, so every existing  >    consumer of the mode should treat it as :block.  The reach is recorded separately, against  >    this barrier's let-binding name, in *cluster-barrier-bindings*.


---
### DEFUN `ANALYZE-MAKE-ASYNC-BARRIER-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 136/137: (make-async-barrier &key mode).  :linear is a PHANTOM barrier on PTX —  >    commit_group/wait_group need no object, so we codegen a constant 0; on SPV it owns a  >    target("spirv.Event") slot to chain OpGroupAsyncCopy events.  The node carries :mode so  >    load-tile/await pick the lowering (Endeavor 137 mode-threading).


---
### DEFUN `ANALYZE-MAKE-ASYNC-BARRIER-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 152 wrapper: builds the barrier node as before, then records the cluster group  >    extent against it when the binding was declared :mode :cluster, so codegen can scale the  >    mbarrier init count.


---
### DEFUN `%CHECK-BARRIER-RING-ARRIVALS`
- **Args**: `(ARRIVALS BMODE LOCATION)`

  > Endeavor 138: validate :arrivals on a barrier ring.  Positive compile-time integer, and  >    REQUIRED for EVERY barrier ring — both modes need the per-stage transfer count:  >      :block  -> the mbarrier init ARRIVAL count.  >      :linear -> the loads-per-stage factor in the cp.async wait_group((ring-count-1)*arrivals).  >    (An earlier note said :linear ignored it; Endeavor 138's :linear ring pipelining needs it too,  >    and requiring it for both keeps an arch-automatic ring kernel portable — the same :arrivals  >    works whether the arch resolves to :block on sm_90 or :linear on sm_80.)  >   >    Why explicit and not inferred: for :block the count must be exact — a hardware mbarrier  >    completes only when BOTH its arrival count and its transaction bytes are met, so too high HANGS  >    the kernel and too low reads a half-arrived tile.  A single make-async-barrier can be inferred  >    (one stage in the text), but through a RING the prologue AND the main loop both load it, so the  >    textual tally (2 prologue + 2 loop = 4) is NOT the per-stage count (2).  Static 'per phase'  >    grouping is fragile and fails silently on the GPU, so we ask.


---
### DEFUN `ANALYZE-MAKE-ASYNC-BARRIER-RING-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 138 (Chapter 2): (make-async-barrier-ring &key ring-count mode arrivals) -> a ring  >    of RING-COUNT async barriers for pipelining.  >   >    Unification: a plain (make-async-barrier) is simply a RING OF 1.  Both build the same  >    semantic-make-async-barrier node; this one just sets :ring-count N.  Codegen allocates  >    [N x i64] of SLM mbarriers and yields the BASE address as an i64 — so (ring-get r i) is  >    nothing but (base + i*8), which load-tile/await already inttoptr back to an mbarrier ptr.  >    That means the whole 137 barrier path is reused verbatim for every slot.  >   >    :ARRIVALS is how many transfers EACH SLOT tracks per pipeline stage.  It is REQUIRED for every  >    barrier ring (both modes) — the mbarrier arrival count on :block, the cp.async wait_group depth  >    factor on :linear — see %check-barrier-ring-arrivals for why it is explicit not scan-inferred.


---
### DEFUN `ANALYZE-MAKE-ASYNC-BARRIER-RING-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 152 wrapper — as above, for a barrier RING.


---
### DEFUN `%BARRIER-RING-FORM-P`
- **Args**: `(FORM)`

  > T if FORM is (ring-get RING i) naming an async-barrier RING; returns the ring symbol.


---
### DEFUN `BARRIER-LOAD-COUNT-OF`
- **Args**: `(BARRIER-FORM)`

  > Endeavor 137138: the mbarrier arrival count for the barrier a load-tile/await refers to.  >    BARRIER-FORM is either the barrier variable SYMBOL, or — Endeavor 138 — a  >    (ring-get BARRIER-RING i) form, in which case the count is the RING's (every slot shares it:  >    each stage issues the same loads).  Defaults to 1.  >   >    For a single barrier this is the scan-counted tally of :block loads naming it; for a ring it is  >    the user's explicit :arrivals, recorded under the ring's binding by  >    analyze-make-async-barrier-ring-expression.  Both land in *async-barrier-load-count*, so  >    consumers need only resolve the ring and look up one table.  >   >    This MUST agree with the count the barrier was init'd with — await re-inits the mbarrier to  >    restart it at phase 0, and re-arming with the wrong count either hangs the kernel (too high)  >    or completes it on a half-arrived tile (too low).


---
### DEFUN `BARRIER-RING-COUNT-OF`
- **Args**: `(BARRIER-FORM)`

  > Endeavor 138: the RING DEPTH of the barrier a load-tile/await refers to (1 for a plain,  >    non-ring barrier).  BARRIER-FORM is either the barrier symbol or a (ring-get RING i) form;  >    resolves to the ring and looks up *async-barrier-ring-counts*.  Used to size the :linear  >    cp.async.wait_group idiom: keep (ring-count - 1) stages of groups in flight.


---
### DEFUN `ANALYZE-SIGNAL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 139: (signal (ring-get empty-ring slot)) — the consumer's manual mbarrier.arrive.  >    Endeavor 152: when the barrier was declared :mode :cluster the arrive must reach PEER  >    workgroups, so tag the node with the group extent for codegen.


---
### DEFUN `BARRIER-INITIAL-PHASE-OF`
- **Args**: `(BARRIER-FORM)`

  > Endeavor 139: the initial await phase (0/1) of the barrier a load-tile/await refers to, or NIL  >    if it is a plain 138 ring (no :initial-state).  BARRIER-FORM is the barrier SYMBOL or a  >    (ring-get RING i) form.  A non-NIL value selects the warp-spec await (phase-tracked, no re-init).


---
### DEFUN `ASYNC-BARRIER-MODE-OF`
- **Args**: `(BARRIER-FORM)`

  > Endeavor 137/138: resolved :mode (:linear/:block) of the barrier a load-tile/await refers to.  >    BARRIER-FORM is either the barrier variable SYMBOL, or — Endeavor 138 — a  >    (ring-get BARRIER-RING i) form, in which case the mode is the RING's (every slot shares it).  >    Defaults to :linear when unknown (bare/older barriers).


---
### DEFUN `%ROLE-NAME-EQ`
- **Args**: `(A B)`

  > Role identity: package-insensitive symbol-name compare, so :producer (keyword) and a  >    bare producer symbol both match.  Roles are normally keywords.


---
### DEFUN `%PARSE-WARP-SPECIALIZATION`
- **Args**: `(EXPR LOCATION)`

  > Parse (with-warp-specialization (ROLE COUNT ...) (ROLE BODY...) ...).  >    Returns (values role-counts role-blocks): role-counts an ordered list of (role . count);  >    role-blocks an alist role -> body-forms.  Validates: even ROLE/COUNT plist with positive  >    integer counts; every block names a declared role; every declared role has exactly one block;  >    no duplicate blocks.


---
### DEFUN `%LOWER-WARP-SPECIALIZATION`
- **Args**: `(EXPR LOCATION &KEY (GATED T))`

  > Endeavor 139 / 146: the PURE SYNTACTIC lowering of with-warp-specialization.  Returns the  >    replacement form; it analyses nothing and has no side effects.  >   >    EXTRACTED FROM THE ANALYZER in endeavour 146 so the AD walk can reuse it.  The walk runs  >    BEFORE semantic analysis, so without this it sees the raw construct and reads a role block  >    `(:consumer ...)` as a call to a function named CONSUMER.  >   >    TWO CONSUMERS, ONE LOWERING.  The alternative was a second, hand-written warp-gated rewrite  >    inside the AD normalizer — which would be free to drift from this one, and a gradient that  >    is correct for a kernel nobody runs is worse than no gradient at all.  Note this differs  >    from how wgmma is handled in the same normalizer: there the backward deliberately uses a  >    DIFFERENT instruction from the forward (sync MMA rather than warpgroup-async), which is a  >    real semantic choice.  Here the backward wants the SAME expansion the forward gets, only  >    earlier — reuse, not substitution.  >   >    (with-warp-specialization (ROLE COUNT ...) (ROLE BODY...) ...).  Splits the  >    workgroup by WARP — warp k runs the role whose cumulative count range contains k.  Lowers to a  >    warp-id-gated nested if: (let ((wsid (to-int (warp-id)))) (if (< wsid t1) BODY1 (if (< wsid t2)  >    BODY2 ...))) where t_i is the running sum of role counts.  Role blocks are warp-UNIFORM (all  >    lanes of a warp take the same branch) but workgroup-DIVERGENT — so an internal workgroup  >    collective (sync-workgroup, a cooperative load-tile) inside a block would DEADLOCK.  Forbidding  >    those is decision B, enforced when the load path is added (Chapter 3 step 2); the skeleton here  >    just lowers the branch.


---
### DEFUN `ANALYZE-WITH-WARP-SPECIALIZATION-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 139: analyzes (with-warp-specialization ...) by lowering it with  >    %lower-warp-specialization and analysing the result.  >   >    Decision B: bind *in-warp-spec-block* around the role-block analysis so a :block load-tile  >    inside a role block is permitted (leader-issued, no workgroup sync) despite the  >    warp-divergent branch the expansion introduces.


---
### DEFUN `ANALYZE-MAKE-C-HANDLE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (make-c-handle <held-ptr-type>).


---
### DEFUN `ANALYZE-GET-POINTER`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (get-pointer <c-handle>) — loads the held pointer from the slot.


---
### DEFUN `ANALYZE-FILL-TILE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (fill-tile T V) for a scratch/SLM tile — workgroup-collective fill of every element of  >    the tensor T to V.  No barrier is inserted; the caller syncs before reading.  Register  >    tiles are handled earlier in the SROA explosion and never reach here.


---
### DEFUN `%MMTS-PARSE`
- **Args**: `(EXPR LOCATION)`

  > Validate + destructure a matrix-multiply-tile-stride form.  Returns  >    (values c-form c-tile k-form k-step grid-y grid-x grid-k body).


---
### DEFUN `%FORM-TREE-MENTIONS-STORE-TILE-P`
- **Args**: `(FORMS)`

  > T if any form in the tree FORMS is a (store-tile ...) / (store-tile-at ...) call.


---
### DEFPARAMETER `*MMTS-SECTIONS*`

  > The section markers of matrix-multiply-tile-stride, in their REQUIRED order.  >    Closed set: a keyword in section position that is not here is an error, because the  >    pre-167 behaviour for a typo'd marker was to silently fold it into the reduction body.


---
### DEFUN `%MMTS-SECTION-ERROR`
- **Args**: `(MESSAGE LOCATION)`

  > Signal a section-grammar error for matrix-multiply-tile-stride.


---
### DEFUN `%MMTS-SPLIT-SECTIONS`
- **Args**: `(BODY &OPTIONAL LOCATION)`

  > Split a matrix-multiply-tile-stride BODY into its four sections.  >    Returns (values LET-BINDINGS PROLOGUE-FORMS REDUCTION-FORMS EPILOGUE-FORMS).  >   >    GRAMMAR.  Sections are introduced by a bare keyword at the top level of the body and run  >    until the next marker, so every section but :let holds an implicit progn.  :let holds  >    exactly one binding group.  The markers must appear in the order given by *mmts-sections*  >    and at most once each.  >   >    ORDER IS ENFORCED, NOT ENCOURAGED.  The split is positional, so a :prologue written after  >    :epilogue would still lower to code that runs BEFORE the K loop -- the text would read one  >    way and execute another with nothing to warn you.  >   >    LEGACY SHAPE.  With neither :let nor :prologue present the body may stay unmarked and the  >    reduction is simply everything before :epilogue, exactly as %mmts-split-epilogue did.  That  >    is what keeps the 41 pre-167 call sites compiling untouched.  Once :let or :prologue appears  >    the boundary between prologue and reduction is no longer inferable, so :body is required.


---
### DEFVAR `*MMTS-TCGEN05-TILE*`

  > Endeavour 208 (D-208-17).  While a matrix-multiply-tile-stride whose C-tile is a tcgen05 accumulator  >    is lowered: that C-tile's symbol.  %mmts-reset-forms then resets it by re-initialisation instead of  >    fill-tile + a workgroup sync.  NIL otherwise.


---
### DEFUN `%MMTS-RESET-FORMS`
- **Args**: `(C-TILE LET-BINDINGS TILE-SPEC RESET-VALUE FILL-SYM SYNC-SYM)`

  > The per-OUTPUT-TILE accumulator reset (BUG 036), decided by WHERE the C-tile is bound.  >   >    Measured 2026-09-17 by compiling both shapes and reading the LLVM IR: a register tile  >    bound INSIDE tile-stride emits its zero CompositeConstruct + store in the grid-x loop  >    body, after grid-x is stored and before the K loop is entered -- precisely the slot this  >    function's fill would occupy.  Bound in the ENCLOSING let it lands in the kernel entry  >    block instead, once per WORKGROUP, which is the BUG 036 exposure.  >   >    So:  >      * register tile in :let      -> NOTHING.  The binding already is the per-tile reset;  >                                     a fill here would be a redundant full-tile zero-write on  >                                     the hot path, correct and invisible to MMA_CORRECT.  >      * register tile outside      -> fill to its DECLARED INIT (pre-167 behaviour, kept).  >      * scratch tile, either place -> fill to 0.0 PLUS a barrier.  make-scratch-matrix takes  >                                     no init, so a scratch tile never self-resets wherever it  >                                     is bound; and fill-tile on scratch is a workgroup-  >                                     collective write that inserts no barrier of its own, so  >                                     the macro (its caller) supplies one.  Endeavour 167  >                                     behaviour change: before this, %mmts-lower gated the  >                                     reset on REGISTER-P and scratch got nothing, leaving  >                                     every scratch call site to hand-write it.  >      * tcgen05 accumulator        -> Endeavour 208 (D-208-17), C-TILE eq *mmts-tcgen05-tile*.  >                                     Bound in :let: NOTHING, the binding is fresh every tile.  >                                     Bound outside: (set! D (%tcgen05-reset D)), which marks it  >                                     FRESH so the first MMA overwrites -- no write to tensor  >                                     memory, no barrier.


---
### DEFUN `%MMTS-LOWER`
- **Args**: `(C-FORM C-TILE TILE-SPEC K-FORM K-STEP GRID-Y GRID-X GRID-K BODY
              LOCATION &OPTIONAL (RESET-VALUE 0.0))`

  > The tile-stride (over TILE-SPEC) + grid-k K/k-step reduction loop.  >   >    Endeavor 167 shape:  >   >      (tile-stride C TILE-SPEC (grid-y grid-x)  >        [ (let (:let BINDINGS)      ; only when :let is present  >            RESET  >            PROLOGUE...  >            (dotimes (grid-k (/ K k-step)) BODY...)  >            EPILOGUE...) ])  >   >    With no :let the wrapping let is omitted entirely, so the legacy call sites lower to  >    byte-identical IR.  RESET comes BEFORE the prologue deliberately: that is what lets a  >    prologue seed the accumulator (a bias tile) instead of being clobbered by the macro.  >   >    Endeavor 137: no auto-store -- the :epilogue holds the explicit store + any fusion.  >    Endeavor 150: refuses a map-elements! on the accumulator inside the reduction body,  >    where the accumulator is only a partial sum.


---
### DEFUN `%MMTS-LET-ACCUMULATOR-ENTRY`
- **Args**: `(C-TILE BODY LOCATION)`

  > The :let binding of C-TILE in a matrix-multiply-tile-stride BODY, or NIL.  >   >    With :let the accumulator's dims and declared init sit INSIDE the macro form, so the  >    lowering reads its own argument instead of peeking at the enclosing let the way  >    %mmts-register-dims-map has to.  That is what lifts the pre-167 constraint that a  >    register accumulator be bound in the directly-enclosing let.


---
### DEFUN `ANALYZE-MATRIX-MULTIPLY-TILE-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (matrix-multiply-tile-stride C C-tile K <k-step> (gy gx gk) SECTIONS...).  >   >    A register C-tile needs a COMPILE-TIME (M N) size-list tile-spec (a register tile has no  >    extents), a scratch C-tile is a real tensor and passes itself as the spec.  Pre-167 the  >    register case could only be recognised by the pre-lowering in src/mma.lisp, which reads  >    the ENCLOSING let; when the tile is bound in :let the constructor is right here, so this  >    path handles it and the emitted inner let trips the SROA explosion on its own.  >   >    Endeavour 208 (D-208-17): a tcgen05 accumulator C-tile -- bound in :let or outside -- takes its  >    tile-spec from its (M N) (it has no extents~), and *mmts-tcgen05-tile* tells %mmts-reset-forms  >    to reset it by re-initialisation.


---
### DEFUN `%MMTS-SCAN-SECTIONS`
- **Args**: `(ARGS)`

  > Pass-1 scan for a matrix-multiply-tile-stride form's ARGS (the form's cdr).  >   >    WHY THIS EXISTS.  Pass 1 lifts every make-scratch-matrix / make-scratch-cell into an  >    implicit kernel argument named <binding>_FROM_<kernel>_<n>, taking <binding> from  >    compiler-context-current-binding-name -- which only the LET scanner ever sets.  A macro  >    form is not a let, so a scratch tile declared in :let was scanned with no binding name,  >    registered as __STORAGE_FROM_<kernel>_<n>, and then codegen went looking for  >    A-TILE_FROM_<kernel>_<n> and found nothing:  >   >      Missing implicit argument A-TILE_FROM_MM_LET_ENVELOPE_1 for (TENSOR FLOAT 2 LOCAL ...)  >   >    The storage was allocated -- it was simply allocated under the wrong name.  So the scan  >    has to walk :let the way scan-operator walks a let's bindings.  >   >    Mirrors that scanner exactly, including its rule that a MULTIPLE-VALUE binding sets no  >    current-binding-name (there is no single variable to name the storage after).


---
### DEFUN `%197-PAIR-ELEM-BYTES`
- **Args**: `(ELEM-TYPE)`

  > Endeavour 197.  Bytes per element for a packable element type (2, 4 or 8), else NIL.  NIL turns  >    %pair-ok-p into a constant 0 and %store-pair into two plain set!s.  >    Endeavour 207: a DERIVED numeric type (q-a-accum over int) packs at its primitive's width.


---
### DEFUN `ANALYZE-%PAIR-OK-P-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%pair-ok-p P0 P1), P0 / P1 aref forms naming adjacent elements of one storage.  >    Type int (like a comparison).  An element type that cannot be packed analyses to the literal 0,  >    so the guarded pair branch is dead and the scalar branch runs.


---
### DEFUN `ANALYZE-%STORE-PAIR-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%store-pair P0 P1 LO HI): one <2 x T> store when LO and HI already have P0's element  >    type and that type packs; otherwise exactly (progn (set! P0 LO) (set! P1 HI)), so conversions  >    and type errors are set!'s own.  The caller guards it with (%pair-ok-p P0 P1).  >    Endeavour 210: LO / HI are compared by their SINGLE-VALUE type.  A function call's node type is the  >    list of its return types -- (FLOAT) -- so an element passed through a store's :transformF never  >    matched FLOAT and every pair fell back to two scalar stores (a B200 tcgen05 store lost all 128 of  >    its st.global.v2).


---
### DEFUN `ANALYZE-%RUN-OK-P-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 215.  Analyzer for (%run-ok-p P0 P1), P0 / P1 aref forms naming adjacent elements of one  >    storage.  Type int.  An element type that does not pack (endeavour 197's rule) analyses to the  >    literal 0, so the guarded wide branch is dead and the pair / scalar arms behind it run.


---
### DEFUN `ANALYZE-%STORE-RUN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 215.  Analyzer for (%store-run P0 .. Pn-1 V0 .. Vn-1): one semantic-store-run when every  >    value already has P0's element type, that type packs, and the run is a whole number of 16-byte  >    vectors; otherwise exactly (progn (set! P0 V0) ... (set! Pn-1 Vn-1)), so conversions and type errors  >    are set!'s own.  Values are compared by their SINGLE-VALUE type (210's rule for :transformF calls).  >    The caller guards it with (%run-ok-p P0 P1).


---
### DEFUN `REGISTER-197-PAIR-STORE-ANALYZERS`

  > Endeavour 197.  Registers %store-pair and %pair-ok-p (internal forms of the accumulator store  >    lowering) in both packages, like the other % forms in register-control-analyzers.  >    Endeavour 215: also %store-run / %run-ok-p (the tcgen05 store's 16-byte arm).


---
### DEFUN `REGISTER-CONTROL-ANALYZERS`

  > Registers all control flow expression analyzers, including loop-vector-stride,  >    tensor-stride, grid-stride, tile-stride, hardware-stride, workgroup-stride,  >    and (111 Phase 1a) load-tile-at / store-tile-at.  >    Endeavor 113: also registers request-load-tile-at and await-request.  >    Endeavour 197: also %store-pair / %pair-ok-p.


---
### DEFUN `%PARSE-MMA-LOWERING-DECL`
- **Args**: `(DECL KERNEL-NAME PROFILE)`

  > Validate a (mma-lowering <keyword>) declaration and return the chosen lowering keyword.  >   >    DECL absent -> the active profile's default (its first :mma-lowerings entry, else :coop-matrix).  >    DECL present -> that lowering, if the profile offers it; otherwise a compile-time REFUSAL.  >   >    The refusal is the point.  Silently falling back to the portable path would hand the user a slow  >    kernel with no way to tell that their request was ignored -- exactly the failure mode that hid  >    :warps-on-a-ring being a no-op through two endeavours.


---
### DEFUN `%TLC-CHECK-ELEM-MATCH-BASE`
- **Args**: `(SRC TILE ENV OP-NAME LOCATION)`

  > BUG 057: refuse a tile-staging op whose SOURCE and DESTINATION element types differ.  >   >    A tile stage is a COPY.  Staging a `float` global into a `half` tile emitted no fptrunc and  >    no `store half`, only `store float ... ptr addrspace(3)` -- 4-byte values into a  >    2-byte-element SLM tile, overrunning it 2x with every element past the first at the wrong  >    offset.  It compiled clean and corrupted memory.  >   >    Refused rather than converted: an implicit fptrunc would put per-element casts inside a bulk  >    staging loop whose entire purpose is speed, and would silently change the numerics of a load  >    the user reads as a copy.  >   >    Both types come from a pure environment lookup, so no sub-expression is re-analysed and no  >    side effect is duplicated.  Skipped whenever either side's element type cannot be determined,  >    which keeps a false refusal off kernels this was never about.  >   >    Endeavour 208: %tlc-check-elem-match (below) wraps this; block codes staged into a uchar tile  >    are accepted before this check.


---
### DEFUN `%TLC-CHECK-ELEM-MATCH`
- **Args**: `(SRC TILE ENV OP-NAME LOCATION)`

  > Endeavour 208 phase 4 wrapper.  A matrix of a microfloat block holds its packed codes, and the  >    source rewrite stages them into a uchar tile: that pair is the byte copy it looks like, so it is  >    accepted.  Every other pair goes to BUG 057's check.


---
### DEFUN `ANALYZE-LOOP-SOA-STRIDE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 222: (loop-soa-stride sv (i) body...) -- each thread gets its indices into the  >    soa-vector SV, exactly as loop-vector-stride over one of its field arrays (they all have  >    length~ sv): it IS (loop-vector-stride (m1~ sv) (i) body...), m1 the struct's first member.  >    Declarations (unroll ...) pass through; the stream default is sized by m1's type.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\analysis\core.lisp`

### DEFVAR `*IN-LANE-DIVERGENT*`

  > Endeavour 194: T when some LANES of a warp may not reach the code being analysed -- inside a branch,  >    a loop bound or a loop exit governed by a per-thread (:divergent or :unknown) value.  A warp  >    collective (shuffle, reduce-warp, to-warp-uniform, sync-warp, or a call to a function containing one)  >    is refused here.  Its workgroup-level partner is *in-divergent-conditional*, which a merely  >    WARP-uniform condition also sets: a barrier needs the whole workgroup, a collective only the warp.


---
### DEFVAR `*194-DIVERGENCE-REASON*`

  > Endeavour 194: why *in-divergent-conditional* is set, for the refusal message -- :conditional (a  >    per-thread if / when / unless / cond), :warp-conditional (a condition only WARP-uniform), or  >    :loop-bound (a loop whose trip count is not uniform).  NIL outside any such scope.


---
### DEFVAR `*194-LOOP-LEVEL*`

  > Endeavour 194: the lowest uniformity of the conditions entered SINCE the innermost dotimes-family  >    loop began.  A return-from-loop records it as the uniformity of that exit.


---
### DEFSTRUCT `%194-LOOP-RECORD`

  > Endeavour 194: what the innermost dotimes-family loop's body contained, judged when the loop ends.  >    EXITS  -- the scope level of each of its own return-from-loop forms.  >    EVENTS -- (kind name location nested) for each barrier (:barrier) or warp collective (:collective)  >              in it, nested loops included: an exit of THIS loop strands threads before all of them.  >              NESTED is T when the event sits in a nested loop or behind a call (BUG 141, SPIR-V).  >    SETS   -- the variables (parameter-defs) set! in it, lowered to the exit level afterwards.


---
### DEFVAR `*194-LOOP*`

  > Endeavour 194: the %194-loop-record of the innermost dotimes-family loop being analysed, or NIL.


---
### DEFSTRUCT `%194-FN-SUMMARY`

  > Endeavour 194: what a function's body does that its CALLERS must know (D3/D4).  >    BARRIER    -- the name of a barrier it reaches (directly or through a callee), or NIL.  >    COLLECTIVE -- the name of a warp collective it reaches, or NIL.  >    RETURNS    -- the uniformity of each (return ...) it executes, joined with the scope it ran in.


---
### DEFVAR `*194-FN-SUMMARY*`

  > Endeavour 194: the %194-fn-summary of the function whose body is being analysed, or NIL.


---
### DEFVAR `*194-FUNCTION-SUMMARIES*`

  > Endeavour 194: function NAME (string) -> %194-fn-summary, filled as each function is compiled.  >    Overloads of one name share an entry, merged conservatively.  Cleared by initialize-compiler.


---
### DEFVAR `*194-LANE-INDEX-NAMES*`

  > Endeavour 194 (D-194-15): names of let-bound variables holding the local thread index --  >    (get-local-linear-id), or (get-local-id 0), through to-ulong / to-uint / to-long / to-int.  The  >    provenance %194-warp-index-division-p needs to see that (/ tid 32ul) is warp-uniform; uniformity values  >    alone cannot, since tid itself is just :divergent.


---
### DEFUN `%194-LEVEL`
- **Args**: `(U)`

  > Endeavour 194: uniformity U as a SCOPE level -- :uniform, :warp-uniform or :divergent.  :unknown  >    proves nothing, so it counts as :divergent.


---
### DEFUN `%194-MEET`
- **Args**: `(A B)`

  > Endeavour 194: the lower of two scope levels, ordered :uniform > :warp-uniform > :divergent.


---
### DEFUN `%194-CURRENT-LEVEL`

  > Endeavour 194: the scope level of the code being analysed right now.


---
### DEFUN `%194-SUMMARY-KEY`
- **Args**: `(NAME)`

  > Endeavour 194: the *194-function-summaries* key for function NAME (a symbol or string).


---
### DEFUN `%194-RECORD-SUMMARY`
- **Args**: `(NAME SUMMARY)`

  > Endeavour 194: stores SUMMARY for function NAME, merging with an overload already stored -- a call  >    site cannot always tell overloads apart, so the merge is the conservative union.


---
### DEFUN `%194-SUMMARY-RESULT`
- **Args**: `(SUMMARY)`

  > Endeavour 194: the uniformity of a call's result from its callee SUMMARY -- the join of every return  >    it executes, whatever the arguments.  :unknown when nothing was recorded.


---
### DEFUN `%194-CLEAR-SUMMARIES`

  > Endeavour 194: forgets every function summary.  Called by initialize-compiler, which lives in  >    src/compiler.lisp -- compiled before this file, hence a function rather than the variable.


---
### DEFUN `%194-LANE-INDEX-NODE-P`
- **Args**: `(N)`

  > Endeavour 194: T when the analysed node N is the local thread index, through casts.


---
### DEFUN `%194-ONE-DIMENSIONAL-WORKGROUP-P`

  > Endeavour 194: T when the function being compiled declares a compile-time workgroup that is 1-D  >    (Y = Z = 1).  Warps are then consecutive runs of the local index on both targets.


---
### DEFUN `%194-WARP-INDEX-DIVISION-P`
- **Args**: `(NODE)`

  > Endeavour 194 (D-194-15): T when the division NODE is (/ <local thread index> K) with K a literal the  >    warp size divides, in a 1-D workgroup -- constant across every warp, so :warp-uniform.  (K need only  >    be a multiple of the width the kernel is compiled against: a smaller real warp divides it too.)


---
### DEFVAR `*176-GENERIC-SCRATCH-RANGE*`

  > Endeavour 176.  Generic (&optional / &key) function name -> (START . COUNT): the scratch counter  >    before its body was scanned, and how many scratch buffers the scan registered.  Set by Pass 1  >    (multi-pass) or at the function's skip point (single-pass); read when its variants are generated.


---
### DEFVAR `*ANALYSIS-ACCESS-MODE*`

---
### DEFVAR `*IN-DISPATCH-CONTEXT*`

  > T when the analyzer is inside a def-kernel/def-grid-function body.  >    Used to restrict GPU built-in calls to kernel entry points only.


---
### DEFVAR `*IN-GRID-LEVEL-CONTEXT*`

  > T when the analyzer is currently inside a (declare (grid-level)) let/progn scope.  >    Grid-level contexts cannot be nested inside each other.


---
### DEFVAR `*IN-WORKGROUP-LEVEL-CONTEXT*`

  > T when the analyzer is currently inside a (declare (workgroup-level)) let/progn scope.  >    Workgroup-level contexts cannot be nested inside each other.


---
### DEFUN `%DVEC-INTEGRAL-TYPE-P`
- **Args**: `(TYPE-SYM)`

  > Returns T if TYPE-SYM is a registered integer (signed or unsigned) Crisp type.


---
### DEFUN `%DVEC-FLOAT-TYPE-P`
- **Args**: `(TYPE-SYM)`

  > Returns T if TYPE-SYM is a registered floating-point Crisp type.


---
### DEFUN `%DVEC-INFER-COMP-TYPE`
- **Args**: `(ELEM-NODE LOCATION)`

  > Returns the component type symbol for a device vector element node.  >    Plain int literals -> 'int, plain float literals -> 'float,  >    typed literals -> their explicit type.  >    Signals crisp-compiler-error for device-vector or unknown types.


---
### DEFUN `%DVEC-ELEMENT-COMPATIBLE-P`
- **Args**: `(ELEM-TYPE COMP-TYPE)`

  > Returns T if ELEM-TYPE (of a subsequent element) is compatible with COMP-TYPE  >    under the first-term coercion rule:  >    - Exact match always passes.  >    - Plain 'int is coercible to any integral comp-type.  >    - Plain 'float is coercible to any float comp-type.


---
### DEFUN `ANALYZE-CRISP-DVEC-LITERAL`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (crisp-vec-literal e1 e2 ...) -- produced by the ##(...) reader macro.  >    Infers the component type from the first element, validates width (2-4) and  >    element type compatibility, then returns a semantic-device-vec-literal node.


---
### DEFUN `%173-WARP-SIZE`

  > Lanes per warp for the current compilation: the active hardware profile's :simd-width,  >    else 32.  Single source of truth -- the shuffle width rules and the SPIR-V subgroup-size  >    gate must agree with this, or a kernel could be checked against one width and run at  >    another.


---
### DEFUN `%ANALYZE-WARP-SIZE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (warp-size) -- folds to a uint literal.  See %173-WARP-SIZE.


---
### DEFUN `REGISTER-WARP-BUILTINS`

  > Registers the warp-id / warp-lane / warp-count GPU builtins in  >    *expression-analyzers* for both :crisp-language and :crisp.compiler.  >    Endeavour 173: also WARP-SIZE, which is NOT a runtime builtin like its three siblings --  >    it folds to an integer LITERAL at analysis time (decision D2).  That is the whole point:  >    a literal is legal where a runtime value is not -- as a loop limit, as the default width  >    of a shuffle, and as the operand of a 172 `+` form, which requires every operand to be  >    provably uniform.  Folding also means the uniformity pre-pass and the AD walk never see a  >    WARP-SIZE operator at all, so neither needs a registration for it.


---
### DEFUN `%GPU-BUILTIN-INFO`
- **Args**: `(BUILTIN-KW)`

  > Returns (base-return-type accepts-dim-p) for a GPU builtin keyword.  >    BASE-RETURN-TYPE: return type when called with no args (nil = void).  >    ACCEPTS-DIM-P: T if the builtin accepts a scalar dimension arg 0/1/2.


---
### DEFUN `%ANALYZE-GPU-BUILTIN`
- **Args**: `(BUILTIN-KW NAME-STR EXPR ENV CONTEXT LOCATION)`

  > Analyzer for all GPU built-in function forms.


---
### DEFVAR `*VOLATILE-VAR-READS*`

  > Set of semantic-var-read nodes whose load should be emitted as volatile.  >    Weak-keyed so entries vanish when the kernel's AST is GC'd.


---
### DEFUN `ANALYZE-%VOLATILE-READ-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (%volatile-read SYM): produces the same semantic node as a plain  >    var-read for SYM, but tags the node in *volatile-var-reads* so codegen  >    emits the load as volatile.  IGC SROA-aliasing workaround.


---
### DEFUN `INITIALIZE-EXPRESSION-ANALYZERS`

  > Registers all expression analyzers; extended for 087-gpu-builtins.  >    Endeavor 103 phase B: adds %volatile-read for the IGC workaround.


---
### DEFVAR `*ASYNC-BARRIER-MODES*`

  > Endeavor 137: map of async-barrier binding SYMBOL -> resolved :mode (:linear/:block).  >          make-async-barrier records its let-binding name here (via  >          compiler-context-current-binding-name); load-tile/await look the barrier variable  >          up to pick the lowering (cp.async/OpGroupAsyncCopy vs TMA/LSC 2D block). Rebound  >          per module for clean state.


---
### DEFVAR `*SCRATCH-CELL-COUNTER*`

  > Monotonic counter for disambiguating scratch cells.  >          Used TWICE per module:  >          1. During Analysis Scan (Pass 1) to generate Implicit Arguments.  >          2. During Codegen (Pass 2) to generate LLVM IR.  >          MUST BE RESET TO 0 BETWEEN PASSES.


---
### DEFVAR `*ASYNC-BARRIER-RING-COUNTS*`

  > Endeavor 138: map of async-barrier-RING binding SYMBOL -> :ring-count.  Presence in this  >          table is also what marks a binding as a BARRIER ring (vs a scratch tile ring), so  >          ring-get can dispatch: a barrier slot is address arithmetic (base + i*8), a tile slot is  >          an offset view.  Rebound per module.


---
### DEFVAR `*ASYNC-BARRIER-LOAD-COUNT*`

  > Endeavor 137 Phase 2d: scan-time map of async-barrier binding SYMBOL -> count of :block  >          load-tiles that reference it.  Becomes the mbarrier init arrival count (each TMA load  >          issues one mbarrier.arrive.expect_tx).  Rebound per module.


---
### DEFVAR `*ASYNC-BARRIER-INITIAL-PHASE*`

  > Endeavor 139: map of async-barrier-RING binding SYMBOL -> initial await phase (0 :waiting /  >          1 :signaled).  Presence marks a WARP-SPEC producer/consumer ring, whose await is  >          phase-tracked and does NOT re-init (unlike a plain 138 ring).  Rebound per module.


---
### DEFVAR `*SCRATCH-TILE-DIMS*`

  > Endeavor 137: scan-time map of (fn . scratch-tile-binding-SYMBOL) -> plist  >          (:element-type E :box-dims (D...) :rank N).  Populated when scanning a  >          make-scratch-{vector,matrix,tensor} binding; consulted when a :block load-tile mints  >          a CUtensorMap descriptor to record the tile-box shape.  Rebound per module.


---
### DEFVAR `*TMA-DESCRIPTOR-INFO*`

  > Endeavor 137: map of CUtensorMap descriptor implicit-arg unique-NAME -> plist  >          (:originator F0 :describes-sym SRC :tile-sym TILE).  Populated at scan when a :block  >          load-tile mints a descriptor.  These are ORIGINATOR-frame symbols; resolve-tma-descriptors  >          walks the carrier chain to turn them into concrete kernel-frame values in *tma-resolved*.  >          PERSISTENT (cleared via clrhash in the compiler reset) — survives to metadata emit.


---
### DEFVAR `*CALL-SITE-ARGS*`

  > Endeavor 137: scan-time map fn-name -> list of (callee-name . explicit-arg-list) for the  >          user-function calls in fn's body.  Used to resolve a descriptor's describes/tile refs  >          down the carrier call chain (args are threaded positionally at each hop).  Rebound per  >          module (only consulted during resolution, which runs inside compile-module).


---
### DEFVAR `*TMA-RESOLVED*`

  > Endeavor 137: map (kernel-name . descriptor-uname) -> plist (:describes NAME  >          :element-type E :rank N :box-dims (D...)), resolved through the carrier chain by  >          resolve-tma-descriptors; read by generate-implicit-signature.  PERSISTENT (cleared via  >          clrhash in the compiler reset) — metadata emit runs after compile-module returns.


---
### DEFVAR `*TMA-COPY-WS-LEADER*`

  > Endeavor 140 (warp-spec leader): semantic-nvvm-tma-tile-copy node -> T when the load-tile  >          :block sits inside a with-warp-specialization role block.  Populated by  >          %analyze-nvvm-tma-load-tile-at (control.lisp); read by the tile-copy codegen (codegen.lisp)  >          to elect laneid==0 of the producer warp rather than global tid==0.  Defined here in core so  >          it is a declared special before both control.lisp and codegen.lisp load.


---
### DEFUN `COMPILE-MODULE`
- **Args**: `(FORMS MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)`

  > Orchestrates the multi-pass compilation of a list of top-level forms.  >    When --differentiate is enabled, pre-injects shadow def-struct forms for  >    AD support before any of the passes see the forms list.


---
### DEFUN `%193-COMPUTE-MAY-DIE-FUNCTIONS`

  > Endeavour 193, Pass 1.5 (multi-pass only).  Seeds *may-die-functions* from every function body  >    Pass 1 captured in *fn-normalized-info* that dies directly, then propagates to callers over  >    *call-graph* -- the same walk propagate-implicit-arguments does for scratch.  Crisp has no  >    recursion, so this terminates.


---
### DEFUN `%193-CURRENT-FUNCTION`
- **Args**: `(CONTEXT)`

  > Endeavour 193.  The name of the function whose body is being analysed, or NIL.


---
### DEFUN `%193-SITE-OF`
- **Args**: `(EXPR)`

  > Endeavour 193.  (FILE . LINE) for EXPR: its own entry; else that of an EQUAL subform of the  >    innermost enclosing read form (EXPR was copied by a body-rewriting macro); else the enclosing  >    form's line (EXPR was built by a macro).


---
### DEFUN `PROPAGATE-IMPLICIT-ARGUMENTS`

  > Phase 4: Traverses the call graph backwards from originators to find all carriers.


---
### DEFUN `%FN-EXPLICIT-PARAMS`
- **Args**: `(FN-NAME)`

  > The LOGICAL explicit parameter symbols of FN-NAME, &out removed.  For a kernel we use the  >    declared signature — its *fn-normalized-info* :params are the EXPLODED physical ABI (a_ptr,  >    a_byte_size, ...) after def-kernel expansion, not the logical tensors.  Sub-functions keep  >    their logical params in *fn-normalized-info*.


---
### DEFUN `%FN-IS-KERNEL-P`
- **Args**: `(FN-NAME)`

  > T if FN-NAME is a kernel entry point.


---
### DEFUN `%KERNEL-PARAM-CONTIGUOUS-TERM`
- **Args**: `(KERNEL SYM)`

  > The :contiguous-term (:row-major / :col-major) of KERNEL's tensor param SYM, from its  >    declared type (resolving a type alias).  The CUtensorMap encode is layout-dependent.  >    Defaults to :row-major.


---
### DEFUN `%FN-CARRIES-DESCRIPTOR-P`
- **Args**: `(FN-NAME UNAME)`

  > T if FN-NAME carries the descriptor implicit UNAME (in its *implicit-arg-map* entry).


---
### DEFUN `%TMA-DOWNSTREAM-CARRIER`
- **Args**: `(FN UNAME)`

  > The callee FN calls that carries descriptor UNAME, plus the explicit args of that call.  >    Returns (values callee-name arg-list) or NIL.


---
### DEFUN `%TMA-CLASSIFY`
- **Args**: `(FN SYM KIND)`

  > Classify SYM in FN's frame for KIND (:describes / :tile).  Returns a concrete  >    (:tensor SYM) / (:tile DIMS ELEM RANK), or (:param SYM) to continue up the chain, or NIL.


---
### DEFUN `%TMA-RESOLVE-REF`
- **Args**: `(FN UNAME KIND &OPTIONAL VISITED)`

  > Resolve descriptor UNAME's KIND reference in FN's frame by substituting through the carrier  >    chain.  Returns concrete (:tensor SYM) / (:tile DIMS ELEM RANK), (:param SYM), or NIL.


---
### DEFUN `RESOLVE-TMA-DESCRIPTORS-BASE`

  > Endeavor 137/140: resolve describes + box-dims through the carrier chain into *tma-resolved*,  >    carrying the :swizzle marking from *tma-descriptor-info*.  >   >    Endeavours 198 / 199: the original resolution; %resolve-tma-load-descriptors narrows its wide :128b boxes and resolve-tma-descriptors adds the TMA STORE descriptors.


---
### DEFUN `%RESOLVE-TMA-LOAD-DESCRIPTORS`

  > Resolve every CUtensorMap descriptor to (:describes :element-type :rank :box-dims :layout :swizzle).  >    Endeavour 198: a :128b box wider than 128 bytes is narrowed to 128 bytes (the hardware limit);  >    the load issues one copy per box (%198-tma-split).


---
### DEFUN `RESOLVE-TMA-DESCRIPTORS`

  > Endeavor 137/140: resolve describes + box-dims through the carrier chain into *tma-resolved*,  >    carrying the :swizzle marking from *tma-descriptor-info*.  Endeavour 198: a :128b box wider than  >    128 bytes is narrowed to 64-column boxes.  >   >    Endeavour 199: a STORE descriptor (:store-box in its info) has no tile to resolve -- its box is the  >    store box and its element type the conversion's.  Store entries are held back from the load  >    resolution (which would warn 'unresolved') and resolved here: describes through the carrier chain,  >    then the fixed box.  The TMA store writes row-major boxes, so a :col-major destination is refused.


---
### DEFUN `MULTI-PASS-MODE-P`

  > Returns T if in multi-pass compilation mode, NIL if in single-pass mode.  >   >    Multi-pass mode builds a call graph, propagates implicit arguments, and  >    allows forward references. Single-pass requires dependency-ordered code.


---
### DEFUN `SINGLE-PASS-MODE-P`

  > Returns T if in single-pass compilation mode, NIL if in multi-pass mode.  >   >    Single-pass mode compiles each form immediately as read, requiring functions  >    to be defined before use (no forward references). Used for fast JIT compilation.


---
### DEFVAR `*SCANNING-FUNCTION-NAME*`

  > The name of the function currently being scanned in Pass 1.


---
### DEFVAR `*SCAN-CALLEES*`

---
### DEFVAR `*SCAN-IS-ORIGINATOR*`

---
### DEFGENERIC `SCAN-FORM`
- **Args**: `(FORM)`

---
### DEFGENERIC `SCAN-OPERATOR`
- **Args**: `(OP ARGS)`

---
### DEFUN `%RESOLVE-ASYNC-BARRIER-MODE-SCAN`
- **Args**: `(ARGS)`

  > Scan-pass resolution of a (make-async-barrier &key mode) form's :mode WITHOUT the Pass-2  >    gating/validation.  Explicit :mode wins; otherwise arch-automatic — :block on a TMA-capable  >    NVIDIA arch (sm_90+), else :linear.  Used to decide at scan time whether a :block load-tile  >    needs a CUtensorMap descriptor implicit arg (Endeavor 137 Phase 2b).


---
### DEFUN `%199-SCAN-REGISTER-TMA-STORE`
- **Args**: `(ARGS)`

  > Endeavour 199, pass 1.  (store-tile-at SRC DEST ORIGIN :via :tma) with SRC a (to-half X) /  >    (to-bfloat16 X): register DEST's CUtensorMap descriptor (marked :store-box, so resolution gives it  >    the store box instead of looking for a tile) and the function's staging buffer, an implicit LOCAL  >    scratch vector of half.  Both once per function.  The staging size is a placeholder here: analysis  >    knows the kernel's local-size and sets it (16 KB per warpgroup).  Anything malformed is left for  >    analysis to refuse with a message.


---
### DEFUN `%SCAN-REGISTER-TMA-DESCRIPTOR`
- **Args**: `(ARGS)`

  > Endeavor 137/140: register a CUtensorMap descriptor for a :block load-tile's SRC; capture the  >    optional :swizzle key (:128b for wgmma) so the hoist emits CU_TENSOR_MAP_SWIZZLE_128B.


---
### DEFUN `SHALLOW-ANALYZE-BODY`
- **Args**: `(FORMS)`

  > Performs a shallow, recursive walk of a function's body.  >   Returns two values:  >   1. A boolean indicating if a side-channel originator was found.  >   2. A list of all unique symbols found in the 'car' of lists (potential function calls).


---
### DEFUN `%PROCESS-DECLAIM`
- **Args**: `(FORM)`

  > Endeavor 126: handle (declaim (precision KEY)) — the first (and currently only)  >    supported declaim: a file-level precision selection. Sets *math-precision* to  >    :fast/:ieee for the rest of the compilation, UNLESS --force-math-precision is  >    active (force locks precision; declaim is then ignored). Runs in both the analysis  >    and codegen passes — each processes the declaim before the functions, so  >    *math-precision* is correct when FP ops are emitted. Unknown declaim clauses are  >    ignored (forward-compatible); an unknown precision key is an error.


---
### DEFUN `VISIT-TOPLEVEL-FORM-BASE`
- **Args**: `(FORM LOCATION VISITOR-FN)`

  > Recursively visits a top-level form, handling macros and progn.  >    Visitor-fn is called as (visitor-fn form location) for def-function forms.  >    Other forms are evaluated if they are not special forms handled by the walker.  >   >    Endeavour 208: visit-toplevel-form (below) wraps this; a def-function form passes through  >    %208-rewrite-block-kernel first.


---
### DEFUN `%220-TEMPLATED-ALIAS-APPLICATION-P`
- **Args**: `(SPEC)`

  > Endeavour 220.  T if SPEC is an application of a TEMPLATED def-type alias -- one registered with  >    template parameters, e.g. (in-vec float :compact).  A list headed by a plain alias, such as the  >    function type (bar => bar), is not.


---
### DEFUN `%220-STORAGE-HANDLE-SPEC-P`
- **Args**: `(SPEC)`

  > Endeavour 220.  T if SPEC is a storage-handle type written out -- a list headed by CELL, VECTOR,  >    MATRIX or TENSOR -- or an application of a TEMPLATED def-type alias, e.g. (in-vec float :compact)  >    (%220-templated-alias-application-p).  Plain aliases are left to the analyzer.


---
### DEFUN `%220-CHECK-TEMPLATE-ALIAS-ARITY`
- **Args**: `(SPEC FORM)`

  > Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or  >    def-function), when it gives fewer arguments than the alias has template parameters -- e.g.  >    (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with  >    'The lists of keys and data are of unequal length'.  The message shows the full shape, and the legal  >    aligns when a parameter is named ALIGN (the built-ins).  Parameter lists carrying lambda keywords  >    (&optional ..) are left alone.


---
### DEFUN `%220-INSTANTIATE-DECLARED-HANDLE-TYPES`
- **Args**: `(FORM)`

  > Endeavour 220.  Before the def-kernel / def-function FORM is visited, run valid-type-p on every  >    storage-handle type its declarations name (%220-storage-handle-spec-p), so the handle's record -- with  >    its accessor functions, e.g. length__tensor_float_1_global_compact_last -- is instantiated now, at  >    top-level time, exactly as a def-type form instantiates it.  Without this, a type that reached a kernel  >    only inline or through a template application left those accessors declared but never defined.  >    An application of a templated alias with too few arguments is refused first  >    (%220-check-template-alias-arity).  Otherwise best effort: a type that fails here is left for the  >    analyzer, which reports it properly.


---
### DEFUN `VISIT-TOPLEVEL-FORM`
- **Args**: `(FORM LOCATION VISITOR-FN)`

  > Endeavour 208 wrapper: a def-function form passes through %208-rewrite-block-kernel (scale-layout  >    declarations; block scratch tiles) before both passes see it; then the original walker.  >   >    Endeavour 220: the storage-handle types declared by a def-kernel form (before it expands and explodes  >    its handles into scalars) or a def-function form are instantiated first  >    (%220-instantiate-declared-handle-types), as a def-type form would instantiate them.


---
### DEFUN `%COMPILE-STANDARD-FUNCTION`
- **Args**: `(FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT
              LOCATION-MAP)`

  > Helper: Compiles a standard (non-generic) function definition.


---
### DEFUN `%SCRATCH-ALLOCATION-FORM-P`
- **Args**: `(FORM)`

  > T when FORM is a (make-scratch-vector|matrix|tensor|cell ...) allocation, by symbol name.


---
### DEFUN `%DEFAULT-SCRATCH-IMPLICIT-NAME`
- **Args**: `(FN-NAME PARAM-NAME)`

  > The implicit-parameter name a scratch DEFAULT of PARAM-NAME in generic function FN-NAME is  >    registered under: <PARAM>-DEFAULT_FROM_<FN>_1.  Built by the same rule the scratch scanners use  >    (<binding>_FROM_<fn>_<n>, interned in the binding's package), with the binding <PARAM>-DEFAULT  >    and a private counter of 1 -- so Pass 1 (which registers it) and instantiation (which binds the  >    parameter to it) compute the same symbol without consulting any table.


---
### DEFUN `%SCAN-GENERIC-DEFAULT-SCRATCH`
- **Args**: `(FN-NAME)`

  > Pass 1, endeavour 176.  When FN-NAME is a generic (&optional / &key) function, register every  >    make-scratch-* DEFAULT of its parameters as an implicit argument of FN-NAME.  Returns T when any  >    was registered (the caller then marks FN-NAME an originator).  >   >    The scan runs with *scratch-cell-counter* rebound to 0: the scanners name scratch by counter, and  >    Pass 2 replays the module-wide counter to find ordinary scratch again.  A default's scratch is  >    never replayed (instantiation binds the parameter to the implicit argument directly), so it must  >    not advance the module-wide count.


---
### DEFUN `%176-GENERIC-SKIP-SCRATCH`
- **Args**: `(NAME BODY)`

  > Endeavour 176.  At the point where Pass 2 (or single-pass compilation) SKIPS generic function NAME,  >    keep the scratch counter in step.  Multi-pass: advance it by the COUNT Pass 1 recorded, since Pass 1  >    advanced it that far while scanning the body.  Single-pass: there was no Pass 1, so scan the body  >    (scan-for-carriers) and the scratch defaults now, and record the counter as the START.


---
### DEFUN `%GENERATE-LAZY-VARIANT-IR`
- **Args**: `(AST-NODE VARIANT-NAME &OPTIONAL BASE-NAME)`

  > BUG 090.  Emit the IR for a lazily instantiated variant whose AST instantiate-generic-function  >    just analyzed.  Instantiation happens mid-analysis of the CALLER, so the builder's insertion  >    point is saved and restored around generation.  Does nothing without a module (Pass 1 /  >    signature-only analysis): the variant is then generated when Pass 2 instantiates it.  >   >    176: with BASE-NAME (the generic function's own name), the current function is bound to it and the  >    scratch counter replayed from the start Pass 1 recorded for it, so scratch in the variant's body  >    rebuilds the names Pass 1 registered (<binding>_FROM_<base>_<n>) -- for every variant alike.


---
### DEFUN `COMPILE-DEF-FUNCTION`
- **Args**: `(FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT
              LOCATION-MAP)`

  > Compiles a single def-function form. Handles optional parameters by generating  > overloaded variants. When *differentiate-p* is T, also generates and compiles  > the _GRAD backward companion after the forward function.


---
### DEFUN `WALK-CODE-FORMS`
- **Args**: `(FORMS VISITOR-FN)`

  > Walks top-level forms, handling macros and progn, and calling visitor-fn on def-function.


---
### DEFUN `ANALYZE-SIGNATURES-PASS`
- **Args**: `(FORMS)`

  > Pass 1: Pre-register differentiable functions, then iterate through forms  > to find and register all function signatures and build the call graph.  > Pre-registration ensures *differentiable-functions* is populated before  > def-kernel macros expand and call generate-backward-walk (feature 052).  > Also scans *template-registry* for HOF templates after walk-code-forms.  >   > Endeavor 120: also captures each function's macro-expanded params/body and  > runs infer-param-uniformity once the call graph is complete.


---
### DEFUN `%UNI-PARAM-NAMES`
- **Args**: `(PARAMS)`

  > Extract ordered parameter names from a def-function parameter list,  >    handling both plain symbols and (name type ...) interleaved specs.


---
### DEFUN `%UNI-COMBINE`
- **Args**: `(STATES)`

  > Taint-max over a list of uniformity STATES. :divergent dominates, then  >    :unknown, otherwise :uniform. (Empty list -> :uniform.)


---
### DEFUN `%UNI-BUILTIN-STATE`
- **Args**: `(OP)`

  > Return :uniform or :divergent if OP is a recognized GPU builtin operator,  >    else NIL. Matched by symbol-name so it is package-agnostic.


---
### DEFUN `%UNI-CONTRIBUTE`
- **Args**: `(CALLEE PARAM-NAME STATE)`

  > Meet STATE into *uni-meet-table*[CALLEE][PARAM-NAME].


---
### DEFUN `%UNI-ANALYZE-LET`
- **Args**: `(FORM ENV)`

  > Uniformity walk of a (let (bindings...) body...) form. Crisp let is  >    let*-like, so bindings extend ENV sequentially. Multi-value bindings bind  >    each var to :unknown (conservative). Returns the state of the last body  >    form.


---
### DEFUN `%UNI-ANALYZE`
- **Args**: `(FORM ENV)`

  > Lightweight uniformity walk of a raw body FORM under ENV (an alist  >    name -> state). Returns FORM's uniformity state; as a side effect,  >    contributes call-site argument states to *uni-meet-table* for every call  >    to a known user function (see infer-param-uniformity).


---
### DEFUN `%UNI-TOPO-ORDER`
- **Args**: `(NODES)`

  > Topological order of NODES (function-name symbols) by *call-graph* edges  >    caller->callee, callers first. Recursion is banned so this is a DAG; any  >    leftover (cyclic) nodes are appended at the end.


---
### DEFUN `INFER-PARAM-UNIFORMITY`

  > Endeavor 120 (Option 1): conservative interprocedural uniformity inference.  >    Seeds kernel (entry-point) parameters as :uniform, then propagates argument  >    uniformity down the call graph (callers processed before callees). A  >    function parameter is inferred :uniform only when EVERY observed call site  >    passes a provably-uniform argument. Results are stored in  >    *inferred-param-uniformity* and applied (upgrade-only) to the  >    body-compilation environment by inject-implicit-arguments.  >   >    Generic/template functions are skipped: their call sites can be created  >    lazily during Pass 2, so the pre-pass cannot see all of them, and an  >    incorrectly-inferred :uniform would be unsafe.


---
### DEFUN `COMPILE-FORMS-PASS`
- **Args**: `(FORMS MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)`

  > Pass 2: Iterates through forms to perform full analysis and codegen.


---
### DEFUN `COMPILE-TOPLEVEL-FORM`
- **Args**: `(FORM LOCATION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT
              LOCATION-MAP)`

  > Analyzes and compiles a single top-level form (used in Pass 2 and single-pass mode).  > When *differentiate-p* is T, also calls %pre-register-hof-templates after each form  > so that with-template-type HOF definitions are available before kernel backward walks  > in single-pass mode.


---
### DEFUN `CHECK-FOR-RECURSION-CYCLES`

  > Iterates through the call graph to find any recursive cycles.


---
### DEFUN `DETECT-CYCLE-FROM-NODE`
- **Args**: `(NODE VISITED VISITING)`

  > Performs a DFS from the given node to detect a cycle.


---
### DEFUN `FIND-VARIABLE-IN-ENV`
- **Args**: `(NAME ENV)`

  > Finds a variable definition in the environment.


---
### DEFUN `VALIDATE-RETURN-TYPES`
- **Args**: `(NAME BODY ENV CONTEXT DECLARED-RETURN-TYPES LOCATION)`

  > Analyzes the function body and validates return types.  >    Fixes: A 1-element list whose sole element is a symbol (e.g. (TOKEN-T)) is always  >    treated as a return-types list, never as a parameterized type. This prevents  >    double-wrapping when the type name is a type alias.


---
### DEFUN `INTERNAL-COMPILE-FUNCTION`
- **Args**: `(NAME EXPLICIT-ENV RETURN-TYPE PARAMS BODY DECLARATIONS LOCATION
              CONTEXT)`

  > Core compilation logic for a function, accepting a pre-parsed environment.  >    Endeavour 194: the body is analysed in a FRESH divergence context -- a template instantiated while  >    its caller is mid-analysis must not inherit the caller's branch -- and leaves a %194-fn-summary that  >    its call sites are checked against (D3/D4).  The inner BLOCK keeps the template early-return on  >    that path, so the summary is recorded whichever way the body ends.


---
### DEFVAR `*DIVERGENT-SCOPE-DEPTH*`

  > Tracks the depth of nested divergent control flow constructs (if, when, etc.  >    with divergent conditions) during semantic analysis.


---
### DEFVAR `*BOUNDARY-STRUCT-PARAMS*`

  > Dynamic variable: list of uppercase param name strings that are def-struct  >    params at the current kernel boundary. Non-nil only when compiling an  >    entry-point kernel body. Nil in regular functions.


---
### DEFVAR `*STRUCT-MUTATING-FUNCTIONS*`

  > Maps uppercase function name (string) -> T for functions that directly or  >    indirectly mutate a struct-typed :in parameter.


---
### DEFUN `%BOUNDARY-STRUCT-TYPE-P`
- **Args**: `(TYPE)`

  > Returns T if TYPE is a symbol naming a registered def-struct (category :struct)  >    in *crisp-structs*. Returns NIL for def-record types (category :record).  >    Uses string-equal for package-agnostic comparison.


---
### DEFUN `%CHECK-STRUCT-BOUNDARY-MUTATION`
- **Args**: `(STRUCT-NODE ENV CONTEXT LOCATION)`

  > Called when a struct member update is about to be emitted.  >    In kernel context (*boundary-struct-params* bound): error if the struct  >    being mutated is a kernel boundary parameter.  >    In function context: mark the current function as struct-mutating if it is  >    mutating an :in parameter.


---
### DEFUN `%CHECK-STRUCT-MUTATING-CALL`
- **Args**: `(OP EXPLICIT-ARG-NODES ENV CONTEXT LOCATION)`

  > Called during function call analysis when OP is in *struct-mutating-functions*.  >    Kernel context: error if any arg is a boundary struct param.  >    Function context: propagate struct-mutating mark if any :in struct param is passed.


---
### DEFVAR `*BOUNDARY-ARRAY-PARAMS*`

  > Dynamic variable: list of uppercase param name strings that are (array T N)  >    params at the current kernel boundary. Non-nil only when compiling an  >    entry-point kernel. Nil in regular functions.


---
### DEFUN `%CHECK-AREF-BOUNDARY-MUTATION`
- **Args**: `(AREF-NODE LOCATION)`

  > Called when a semantic-aref is the target of a set!.  >    Error 01: If the array-node is a direct var-read in *boundary-array-params*, error.  >    Error 02: If the array-node is a call (accessor) whose first arg is a boundary struct, error.


---
### DEFUN `%DECLARED-LOCAL-SIZE-DIMS`
- **Args**: `(DECLARATIONS)`

  > Endeavour 182.  The compile-time workgroup extents from a (local-size :set-to X) among DECLARATIONS --  >    X an integer, a list of integers, or a quoted list -- as a list of 1-3 integers; NIL when the kernel  >    declares none, or one not fixed at compile time.


---
### DEFUN `%PARSE-OCCUPANCY-TARGET-DECL`
- **Args**: `(NAME DECLARATIONS)`

  > Endeavour 182.  Validates kernel NAME's (occupancy-target N) among DECLARATIONS.  Returns  >    (values present-p value): PRESENT-P is NIL when there is no such declaration; VALUE is a positive  >    integer (threads per compute unit) or NIL (opt out of the profile's automatic bound).


---
### DEFUN `%PARSE-REGISTER-BUDGET-DECL`
- **Args**: `(NAME DECLARATIONS LABEL)`

  > BUG 135.  The value of the (LABEL N) declaration among DECLARATIONS, or NIL when there is none.  >    N must be a positive integer literal: it reaches ptxas as a directive.


---
### DEFUN `%RECORD-REGISTER-BUDGETS`
- **Args**: `(NAME DECLARATIONS)`

  > BUG 135.  Validates NAME's (max-registers N) and (warn-max-registers N) and records them in  >    *kernel-register-budgets*, clearing any left by an earlier compile.  Refused on a function that  >    is not an entry point: a register limit belongs to the kernel it is compiled into.


---
### DEFUN `%MF-REFUSE-BLOCK-AT-BOUNDARY`
- **Args**: `(NAME DECLARATIONS)`

  > Endeavour 206: a kernel takes handles, and builds a record that holds them inside, because what a  >    host would pass for a record of handles is not defined.  Functions and grid functions may take one.


---
### DEFUN `%227-UNQUOTE-SET-TO`
- **Args**: `(DECL)`

  > BUG 174.  DECL with a quoted :set-to -- (local-size :set-to '(16 8)), read as (QUOTE (16 8)) --  >    replaced by the list itself, when DECL is a global-size / local-size / num-groups declaration;  >    anything else unchanged.  The analysis accepted the quote, but both hoisters crashed on it ('The value  >    QUOTE is not of type REAL'); normalised here, once, nothing downstream ever sees it.


---
### DEFUN `INTERNAL-DEF-FUNCTION`
- **Args**: `(NAME PARAMS DECLARATIONS BODY LOCATION)`

  > Endeavor 152: binds *current-kernel-cluster-dims* and *current-kernel-is-backward* around the  >    body analysis.  Otherwise identical to the Phase 2 definition.  >    Endeavour 182: also binds *analyzing-function*, so a stream loop is attributed to the function it is  >    in (*stream-functions*), and records an entry point's (occupancy-target ...).  >    BUG 135: records the kernel's register budgets.  Endeavour 206: refuses a microfloat block at the  >    kernel boundary.  >    BUG 174: a quoted dispatch :set-to ('(16 8)) is unquoted first (%227-unquote-set-to).


---
### DEFUN `%UNIFORMITY-JOIN`
- **Args**: `(STATES)`

  > The uniformity of a value computed from parts whose uniformity STATES are given: :divergent if any  >    part is, :uniform only if every part is, :unknown otherwise.  >    Endeavour 194: :warp-uniform when every part is :uniform or :warp-uniform (and not all :uniform).


---
### DEFUN `%UNIFORMITY-OF-ALL`
- **Args**: `(NODES ENV)`

  > %uniformity-join over the uniformity of each of NODES, computed in order.


---
### DEFUN `%212-VOTE-NODE-P`
- **Args**: `(NODE)`

  > Endeavour 212: T when NODE is a semantic-hw-op for a warp vote.


---
### DEFUN `CALCULATE-UNIFORMITY-STATE`
- **Args**: `(NODE ENV)`

  > Recursively determines the uniformity state of an analyzed semantic AST node.  >    Returns :uniform, :warp-uniform (Endeavour 194), :divergent, or :unknown.  >    - Literals are :uniform.  >    - Variables are looked up in the env for their stored uniformity. If env lookup  >      fails or missing, defaults to :unknown. Kernel arguments are initialized to :uniform.  >    - GPU Builtins: per-work-item ids (get-global-id/get-local-id/*-linear-id/  >      get-global-id-abs) are :divergent; ids/sizes/offsets constant across the  >      workgroup (get-workgroup-id, get-num-groups, get-*-work-size, get-global-offset,  >      get-work-dim, get-*-linear-size, get-total-*) are :uniform.  >    - Math operations (add, sub, mul, etc): if all args are :uniform, it is :uniform.  >      If any arg is :divergent, it is :divergent. Otherwise :unknown.  >    - Casts/conversions (to-*, as-*) are passthrough: same uniformity as the operand.  >    - Memory reads (aref) are :divergent (or :unknown) unless explicitly cast.  >    Endeavour 212: a warp vote (warp-ballot / warp-any? / warp-all?) is :warp-uniform (:uniform when its  >    predicate is).


---
### DEFUN `ANALYZE-BODY-EXPRESSIONS`
- **Args**: `(BODY-LIST ENV CONTEXT LOCATION)`

  > Recursively analyzes a list of expressions.


---
### DEFUN `ANALYZE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Recursively analyzes a *single* expression.  >    Endeavour 219: a bare T that names no variable is refused with a message pointing to `true`.


---
### DEFUN `ANALYZE-FUNCTION-CALL`
- **Args**: `(OP EXPR ENV CONTEXT LOCATION)`

  > Analyzes a function call expression.  >    Checks for struct immutability violations via %check-struct-mutating-call.  >    Extended (091): grid functions can only be called from a dispatch context.  >    Endeavour 193: a call to a function that may die makes the caller may-die too.  Multi-pass compiles  >    know this from Pass 1.5 already; --single-pass relies on this.  (A lazily instantiated variant marks  >    itself when its own body is analysed.)  >    Endeavour 194 (D4, F3): a call reaches whatever its callee reaches.  A callee that contains a  >    barrier is refused where only some threads of the workgroup arrive; one that contains a warp  >    collective, where lanes may have split.  Both are recorded for the enclosing loop and the caller's  >    own summary, so the rule is transitive.


---
### DEFUN `SEMANTIC-NODE-TYPE`
- **Args**: `(NODE)`

  > Returns the Crisp type of a semantic node.  >    Extended for 092-dotimes and 114 Phase B (semantic-nvvm-cp-async-*).  >    Endeavour 197: semantic-store-pair, semantic-pair-ok-p.  Endeavour 199: semantic-wgmma-tma-store.  >    Endeavour 200 (BUG 145): semantic-while (void).  >    Endeavour 208: semantic-tcgen05-op.


---
### DEFUN `SEMANTIC-NODE-SOURCE-LOCATION`
- **Args**: `(NODE)`

  > Returns the source location of a semantic node.  >    Extended for 092-dotimes and 114 Phase B.  >    Endeavour 197: semantic-store-pair, semantic-pair-ok-p.  Endeavour 199: semantic-wgmma-tma-store.  >    Endeavour 200 (BUG 145): semantic-while.  >    Endeavour 208: semantic-tcgen05-op.


---
### DEFUN `GET-SINGLE-VALUE-TYPE`
- **Args**: `(NODE)`

  > Returns the type of a semantic node, assuming a single-value context.  >   If the node's type is a list (e.g., from a multi-value function call),  >   this returns the first type in the list. Otherwise, it returns the type as-is.


---
### DEFUN `WALK-AND-MAP-LOCATIONS`
- **Args**: `(EXPR LOCATION MAP COUNTER)`

  > Recursively walks an S-expression, populating a map from location paths to line numbers.


---
### DEFUN `GENERATE-LOCATION-MAP`
- **Args**: `(FORMS)`

  > Creates a map from S-expression location paths to virtual line numbers.


---
### DEFUN `COMPILE-CRISP-FORM-TO-IR-STRING`
- **Args**: `(CRISP-FORM &KEY (DEBUG-P NIL))`

  > Takes a single Crisp s-expression (like a def-function form),  >   compiles it, and returns its LLVM IR as a string.  >   This is a developer utility for REPL use and testing.


---
### DEFUN `%TRY-PARSE-TYPED-LITERAL`
- **Args**: `(EXPR LOCATION)`

  > If EXPR is a symbol whose name matches <integer><suffix> or <number><suffix>,  >    returns a semantic-literal node with the appropriate Crisp type and value.  >    Suffixes (symbols are already upcased by the SBCL reader):  >      BF -> bfloat16   UC -> uchar   UL -> ulong   US -> ushort  >      U  -> uint       S  -> short   L  -> long     C  -> char  >      H  -> half       F  -> float   D  -> double  >    Multi-character suffixes are tested first to avoid BF matching F,  >    UL matching L, etc.  Returns NIL if EXPR does not match.


---
### DEFUN `%EXTRACT-FN-BODY-AND-DECLARATIONS`
- **Args**: `(BODY-AND-LOC)`

  > Helper: Splits the body-and-loc of a function into declare-forms, flat declarations, and the actual fn-body.


---
### DEFUN `%DETECT-HOF-PARAM-VIA-FUNCALL`
- **Args**: `(PARAMS FN-BODY)`

  > Helper: Scans parameters for one that is funcall'd in the body.  >    Returns (values fn-param-idx fn-param-sym float-param-syms).


---
### DEFUN `%REGISTER-HOF-ENTRY`
- **Args**: `(NAME TYPE-DESC PARAMS FN-PARAM-IDX FN-PARAM-SYM FLOAT-PARAM-SYMS
              CLEAN-BODY N-FLOAT-PARAMS N-RETURN)`

  > Helper: Registers a HOF in *differentiable-hof-store* and *differentiable-functions*.


---
### DEFUN `%REGISTER-STANDARD-DIFFERENTIABLE-ENTRY`
- **Args**: `(NAME TYPE-DESC N-FLOAT-PARAMS N-RETURN &KEY OPTIMISTIC-P)`

  > Helper: Registers a non-HOF function in *differentiable-functions*.


---
### DEFUN `%LAMBDA-LIST-GENERIC-P`
- **Args**: `(PARAMS)`

  > T when lambda list PARAMS has &optional or &key -- a generic function whose variants are instantiated  >    lazily.  Matched by name, so the reading package does not matter.


---
### DEFUN `%PRE-REGISTER-DIFFERENTIABLE-FNS`
- **Args**: `(FORMS &OPTIONAL RECORD-INFO)`

  > When *differentiate-p* is T, walk FORMS for def-function forms and  > pre-register them in *differentiable-functions* (and *differentiable-hof-store*  > for HOF functions). Handles top-level def-function, progn, and with-template-type.  > Guards parse-function-declarations against unknown-type errors from brand types  > that are not yet registered at pre-registration time.  >   > 101 widening: records / structs / derived-from-record-or-struct contribute  > their runtime-field count to the differentiable-param count, and a function  > with any tensor or cell parameter is differentiable (handle-grad pathway).  >   > RECORD-INFO is an alist of (NAME-STR . FIELD-COUNT) built by  > %scan-forms-for-record-info at top-level call.  Recursive calls reuse it.


---
### DEFUN `%PRE-REGISTER-HOF-TEMPLATES`

  > When *differentiate-p* is T, scan *template-registry* for def-function templates  > that use (funcall <param> ...) in their body, indicating a HOF parameter. Pre-register  > each such template in *differentiable-hof-store* and *differentiable-functions*.  > Must be called after walk-code-forms so *template-registry* is populated.


---
### DEFUN `%TREE-HAS-FUNCALL-P`
- **Args**: `(TREE TARGET-SYM)`

  > Returns T if any subtree in TREE contains (funcall TARGET-SYM ...).


---
### DEFUN `%DVEC-TYPE-LOOKUP`
- **Args**: `(TYPE-SYM)`

  > Returns the crisp-type entry for TYPE-SYM if it is a registered device-vector  >    type, trying both :crisp-language and :crisp.compiler packages.  >    Returns NIL when TYPE-SYM is not a device-vector type.


---
### DEFUN `%DVEC-CHECK-CELL-WRITE-ACCESS`
- **Args**: `(AREF-NODE LOCATION)`

  > Signals crisp-compiler-error if the cell accessed through AREF-NODE is  >    read-only.  The check examines the mangled struct name for 'READ-ONLY'.


---
### DEFUN `ANALYZE-DVEC-COMPONENT-REF`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (x~ v), (y~ v), (z~ v), (w~ v) -- device-vector component accessors.  >    The operator symbol determines the 0-based LLVM element index (0..3).  >    Returns a semantic-extract-value node whose type is the scalar component type.  >   >    Brand-instance gensyms (e.g. VALUE-T-204 derived from float2) are resolved  >    to their concrete device-vector base type via *type-derivation-graph* before  >    width and component-scalar extraction.  >   >    In :write mode (inside a set! target), also validates that a cell-deref  >    aggregate is not read-only.


---
### DEFUN `%MV-RESOLVE-SRC-TYPE`
- **Args**: `(SRC-TYPE)`

  > Resolve a source storage-handle type to a canonical list.  >    Handles type aliases, mangled symbols (e.g. TENSOR_INT_1_...),  >    (vector ...) / (matrix ...) sugar, and already-canonical lists.  >    Returns (CELL elem addr access) or (TENSOR elem N addr access align), or NIL.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\analysis\ops.lisp`

### DEFUN `%NARY-FOLD-LEFT`
- **Args**: `(EXPR)`

  > (op a b c d) as ((op (op (op a b) c) d)): a LEFT fold, Common Lisp's order -- ((a*b)*c) -- and the  >    only one an IEEE compiler may use.  Each step is an ordinary two-operand form, so typing,  >    promotion and AD are exactly those of the nested form written by hand.


---
### DEFUN `%NARY-CHAIN-COMPARISON`
- **Args**: `(EXPR)`

  > (< a b c) as (and (< a b) (< b c)), Common Lisp's meaning.  Every operand is evaluated once and in  >    order: a non-atomic one is bound to a temporary first (a symbol or a literal is used directly).


---
### DEFUN `%NARY-ARITH-PROLOGUE`
- **Args**: `(EXPR OP-STRING LOCATION)`

  > For (OP ...) with other than two operands: the form to analyze INSTEAD (a left fold, or the lone  >    operand of (+ x) / (* x)), or an error.  NIL for exactly two operands.


---
### DEFMACRO `DEF-BINARY-OP-ANALYZER`
- **Args**: `(NAME NODE-CONSTRUCTOR OP-STRING)`

---
### DEFUN `ANALYZE-SUB-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `(- ...)` expression.  With two arguments, subtraction.  With ONE, negation -- analyzed as  >    (* x -1), exact IEEE negation including -0.0 and infinities (BUG 095).


---
### DEFUN `%REQUIRE-ARITY`
- **Args**: `(EXPR WANT OP-STRING LOCATION)`

  > Errors unless (OP ...) EXPR has exactly WANT operands (BUG 127: never drop one silently).


---
### DEFMACRO `DEF-UNARY-MATH-ANALYZER`
- **Args**: `(NAME NODE-CONSTRUCTOR OP-STRING)`

---
### DEFMACRO `DEF-BINARY-MATH-ANALYZER`
- **Args**: `(NAME NODE-CONSTRUCTOR OP-STRING)`

  > Endeavor 128: analyzer for a binary FP math intrinsic (pow, atan2). Both args  >    must be float; the result type is the (promoted) argument type.


---
### DEFMACRO `DEF-COMPARISON-ANALYZER`
- **Args**: `(NAME NODE-CONSTRUCTOR OP-STRING)`

---
### DEFUN `TRY-CONSTANT-FOLD`
- **Args**: `(NODE)`

  > Attempts to reduce a semantic node to a semantic-literal if possible.


---
### DEFUN `ANALYZE-INC!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-DEC!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

---
### DEFUN `ANALYZE-CAST-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a to-XXXX or as-XXXX cast expression.


---
### DEFUN `ANALYZE-TRUNCATE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (truncate val) -> (values int rem).


---
### DEFUN `ANALYZE-VALUE-CAST-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes the generic (to type value) form.


---
### DEFUN `ANALYZE-GENERIC-AS-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes the generic (as type value) form.  >    Extended to handle brand application forms like (index-t fc) where  >    index-t is a brand, resolving to the concrete target type before validation.


---
### DEFUN `CREATE-IMPLICIT-CAST`
- **Args**: `(NODE TARGET-TYPE LOCATION)`

  > Wraps node in an implicit cast to target-type.


---
### DEFUN `ANALYZE-BITCAST-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Handler for explicit (as-bits type val) or aliased calls.


---
### DEFUN `%ANALYZE-ATOMIC-RMW-EXPRESSION`
- **Args**: `(OP EXPR ENV CONTEXT LOCATION &KEY NO-DELTA)`

  > Shared helper for all atomic RMW analyzers.  > OP is a keyword (:add :sub :min :max :xchg).  > Target (second element of EXPR) must be an aref expression like (~ vec idx).  > When NO-DELTA is T (for atomic-inc!/atomic-dec!), synthesizes a literal-1 delta.  >   > Target analysis runs with *analysis-access-mode* = :write so &out params can  > serve as atomic-RMW targets — the read is part of the write.  Matches the  > set!  analyzer's behavior in analysis/structs.lisp.


---
### DEFUN `ANALYZE-ATOMIC-ADD!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-add! target delta) — atomic fetch-and-add.


---
### DEFUN `ANALYZE-ATOMIC-SUB!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-sub! target delta) — atomic fetch-and-subtract.


---
### DEFUN `ANALYZE-ATOMIC-INC!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-inc! target) — atomic increment by 1.


---
### DEFUN `ANALYZE-ATOMIC-DEC!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-dec! target) — atomic decrement by 1.


---
### DEFUN `ANALYZE-ATOMIC-MIN!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-min! target val) — atomic fetch-and-min.


---
### DEFUN `ANALYZE-ATOMIC-MAX!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-max! target val) — atomic fetch-and-max.


---
### DEFUN `ANALYZE-ATOMIC-XCHG!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-xchg! target new-val) — atomic exchange.


---
### DEFUN `ANALYZE-ATOMIC-SET!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-set! target new-val) — alias for atomic-xchg!.


---
### DEFUN `%195-CHECK-ATOMIC-ACCESS-ELEM`
- **Args**: `(OP-NAME ELEM-TYPE LOCATION)`

  > Endeavour 195 D-195-4.  Refuse an atomic-load / atomic-store! whose element is not a 32- or 64-bit  >    scalar -- int, uint, long, ulong, float or double.  An atomic load or store is one machine word.


---
### DEFUN `%195-CHECK-ARITY`
- **Args**: `(OP-NAME EXPR EXPECTED LOCATION)`

  > Endeavour 195.  EXPR must have exactly EXPECTED arguments.


---
### DEFUN `%195-ANALYZE-ATOMIC-PLACE`
- **Args**: `(OP-NAME EXPR ENV CONTEXT LOCATION)`

  > Endeavour 195.  Analyse the PLACE of an atomic-load / atomic-store! (EXPR's second element) and  >    return its semantic-aref.  >   >    The place is analysed in WRITE access mode for BOTH operators (D-195-9).  A plain read of an &out  >    parameter is refused, and every atomic RMW is exempt from that because it analyses its place in  >    write mode.  The arrays a kernel publishes into and polls are its &outs, so atomic-load needs the  >    same exemption or it could not replace an (atomic-add! place 0) poll.


---
### DEFUN `%195-CHECK-STORE-VALUE-TYPE`
- **Args**: `(TARGET-NODE VALUE-NODE LOCATION)`

  > Endeavour 195.  atomic-store! obeys set!'s element rule (186, BUG 059): an element holds exactly its  >    own type.  Reuses %check-element-store-type and renames the operator in its message.


---
### DEFUN `ANALYZE-ATOMIC-LOAD-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-load place) -- endeavour 195.  A RELAXED, DEVICE-scope atomic read of PLACE that  >    returns its value.  Not a read-modify-write: PTX ld.relaxed.gpu, SPIR-V OpAtomicLoad.  Represented  >    as a semantic-atomic-rmw with op :load and no delta (D-195-5).


---
### DEFUN `ANALYZE-ATOMIC-STORE!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-store! place value) -- endeavour 195.  A RELAXED, DEVICE-scope atomic write of  >    VALUE to PLACE.  Not an exchange (that is atomic-xchg!): its type is void, like set! (D-195-3).  >    PTX st.relaxed.gpu, SPIR-V OpAtomicStore.  A semantic-atomic-rmw with op :store; the value rides  >    in the delta slot.


---
### DEFUN `REGISTER-195-ATOMIC-ACCESS-ANALYZERS`

  > Endeavour 195.  Registers atomic-load / atomic-store! under both packages, like the 082 atomics.


---
### DEFUN `ANALYZE-MOD-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (mod x y): the remainder of FLOOR division -- its sign follows the divisor, so  >    (mod -1 4) is 3 (Common Lisp mod; endeavour 185).  Integers and floats.


---
### DEFUN `ANALYZE-REM-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (rem x y): the remainder of TRUNCATING division -- its sign follows the dividend,  >    like C++ % (Common Lisp rem; endeavour 185).  Integers and floats.


---
### DEFUN `%HW-TYPE-PARTS`
- **Args**: `(TYPE-NAME)`

  > Decompose TYPE-NAME for the endeavour-170 type rules. Returns  >    (values ELEMENT-CATEGORY ELEMENT-BITS LANES BASE-NAME): LANES is NIL for a scalar, the lane count  >    for a device vector; BASE-NAME is the element type's name string ("HALF", "BFLOAT16", ...).  >    Returns NIL for anything that is not a known scalar or device vector.


---
### DEFUN `%HW-TYPE-NAMED`
- **Args**: `(BASE-NAME LANES)`

  > The registered type symbol for element BASE-NAME with LANES lanes (NIL = scalar), or NIL.


---
### DEFUN `%HW-UNSIGNED-COUNTERPART`
- **Args**: `(TYPE-NAME)`

  > Unsigned type with the same width and lane count as integer TYPE-NAME (char4 -> uchar4).  >    An unsigned TYPE-NAME is returned as-is.


---
### DEFUN `%HW-FAIL`
- **Args**: `(LOCATION FMT &REST ARGS)`

  > Signal the endeavour-170 type error: a crisp-type-error whose message is FMT applied to ARGS.


---
### DEFUN `%HW-CHECK-MULTIPLIER-ACCUMULATOR`
- **Args**: `(OP A-TYPE B-TYPE C-TYPE LOCATION FAMILY)`

  > Shared rules for the accumulator ops (op-fma: FAMILY :float; op-imad / op-imad-sat: :int).  >    a and b must be the same type of FAMILY; c must be the same family, the same lane count, and at  >    least as wide. For :int, c must also have the same signedness. For 16-bit floats, a c of  >    equal width must be the SAME format (half and bfloat16 are not interchangeable).


---
### DEFUN `%HW-OP-RESULT-TYPE`
- **Args**: `(OP ARG-TYPES LOCATION)`

  > The result type of endeavour-170 OP applied to ARG-TYPES, or a crisp-type-error.


---
### DEFUN `%HW-SAT-INTERIOR-RESULT-TYPE`
- **Args**: `(ARG-TYPES LOCATION)`

  > Result type of the internal (%hw-sat-interior R): float for an integer scalar R, floatN for an  >    integer device vector with N lanes.


---
### DEFUN `ANALYZE-HW-OP-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes an endeavour-170 hardware math op form, e.g. (op-fma a b c), or an internal  >    AD helper form such as (%hw-sat-interior r).


---
### DEFPARAMETER `*SHUFFLE-OP-NAMES*`

  > Crisp operator name -> shuffle op keyword.


---
### DEFPARAMETER `*SHUFFLE-VALUE-TYPES*`

  > Scalar types a shuffle may move.  The 32-bit ones are one hardware instruction; the  >    64-bit ones are decomposed into hi/lo halves by codegen (D9).


---
### DEFUN `%SHUFFLE-LITERAL-INTEGER`
- **Args**: `(NODE)`

  > The integer value of NODE if it is a compile-time integer literal, else NIL.  >    (warp-size) folds to such a literal, so (shuffle v n (warp-size)) is accepted.


---
### DEFUN `%SHUFFLE-RESOLVE-WIDTH`
- **Args**: `(WIDTH-NODE OP-NAME LOCATION)`

  > Validates and returns the segment width for a shuffle (D4).  WIDTH-NODE may be NIL, in  >    which case the width is the whole warp.


---
### DEFUN `%ANALYZE-SHUFFLE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (shuffle|shuffle-up|shuffle-down|shuffle-xor VALUE INDEX [WIDTH]).


---
### DEFUN `%TYPE-EXTREME-SCALAR-INFO`
- **Args**: `(EXPR LOCATION)`

  > Validate (type-min|type-max|type-infinity T) and return (values T category bits) for T's scalar  >    type, where category is :signed-int, :unsigned-int or :float and bits its width.  Refuses, naming  >    what the argument must be, when T is missing or not a numeric scalar type.


---
### DEFUN `%FLOAT-TYPE-EXTREME`
- **Args**: `(TYPE-SYM BITS)`

  > The largest FINITE value of floating-point type TYPE-SYM (BITS wide), as a Lisp float.


---
### DEFUN `%ANALYZE-TYPE-MIN`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (type-min T): the most negative value of numeric scalar type T, as a constant of type  >    T.  For a floating-point T that is the most negative FINITE value (see the section header).


---
### DEFUN `%ANALYZE-TYPE-MAX`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (type-max T): the most positive value of numeric scalar type T, as a constant of type  >    T.  For a floating-point T that is the most positive FINITE value (see the section header).


---
### DEFUN `%ANALYZE-TYPE-INFINITY`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (type-infinity T): positive infinity, as a constant of floating-point type T.  Negate it  >    for negative infinity.  Meaningful under :ieee precision; an integer T has no infinity and is  >    refused.


---
### DEFPARAMETER `*185-DIVMOD-OPS*`

  > Crisp operator name -> integer division rounding mode (endeavour 185).


---
### DEFUN `%185-INT-CATEGORY-P`
- **Args**: `(TYPE-NAME)`

  > T when TYPE-NAME is a signed or unsigned integer SCALAR type.


---
### DEFUN `%185-FLOAT-CATEGORY-P`
- **Args**: `(TYPE-NAME)`

  > T when TYPE-NAME is a floating-point SCALAR type.


---
### DEFUN `%185-ANALYZE-INT-OPERANDS`
- **Args**: `(OP-NAME A-FORM B-FORM ENV CONTEXT LOCATION)`

  > Analyzes the two operands of integer division OP-NAME and returns (values a-node b-node type).  >    Both must be the same integer scalar type; an integer LITERAL operand is coerced to the other  >    operand's type (as mod does), since a literal is INT only because of how the reader spells it.  >    Float operands are an error: two-argument floor / ceil / round are integer division.


---
### DEFUN `ANALYZE-ROUNDING-DIVISION-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes floor / ceil / round (endeavour 185, decision D2):  >      (floor x)    float x -> int, rounded toward -infinity (ceil: +infinity; round: nearest, ties even);  >                   an integer x is returned unchanged  >      (floor a b)  integer division, chapter 32/06 -- the QUOTIENT here; the remainder is available  >                   through a multiple-value binding (see %185-maybe-divmod-node).


---
### DEFUN `%185-MAYBE-DIVMOD-NODE`
- **Args**: `(INIT-FORM BINDING-VARS ENV CONTEXT LOCATION)`

  > D1: when a let binds TWO OR MORE variables to (/ a b), (floor a b), (ceil a b) or (round a b),  >    returns the two-value quotient / remainder node; otherwise NIL (the caller analyzes INIT-FORM  >    normally).  Float operands of / are refused here: float division has no second value.


---
### DEFPARAMETER `*185-MATH-OP-NAMES*`

  > Endeavour 185 P1: the math operator names analyzed by analyze-185-math-op.


---
### DEFUN `%185-OP-NAMED-P`
- **Args**: `(SYM NAME)`

  > T when SYM is a symbol whose name is NAME (any package).


---
### DEFUN `%185-CRISP-SYM`
- **Args**: `(NAME)`

  > The :crisp-language symbol NAME -- what the AD walk must emit so the backward source reads  >    like user source.


---
### DEFUN `%185-COERCE-LITERAL-NODE`
- **Args**: `(FORM NODE TO-TYPE ENV CONTEXT LOCATION POS)`

  > If FORM is a numeric literal whose node type is not TO-TYPE, re-analyze it as (TO-<TO-TYPE> FORM);  >    otherwise return NODE.  A literal has no independent type worth defending.


---
### DEFUN `ANALYZE-185-MATH-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes sqrt / rsqrt / abs / clamp / *! (endeavour 185 P1).


---
### DEFPARAMETER `*185-BIT-OP-NAMES*`

  > Endeavour 185 P2: the integer bit operator names analyzed by analyze-185-bit-op.


---
### DEFPARAMETER `*211-SHIFT-OP-NAMES*`

  > Endeavour 211: the shift / rotate operators analyzed by analyze-211-shift-op.  Each takes (x count);  >    the count is taken modulo x's width.


---
### DEFUN `ANALYZE-211-SHIFT-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (shift-left x n) / (shift-right x n) / (rotate-left x n) / (rotate-right x n) (endeavour 211).  >    X is a scalar integer and fixes the result type; N may be any integer type (codegen converts it to X's  >    type, which cannot change its low bits, so 'N mod width' is the same either way).  shift-right is  >    logical for an unsigned X, arithmetic for a signed one.


---
### DEFPARAMETER `*212-VOTE-OP-NAMES*`

  > Endeavour 212: the warp vote operators and the semantic-hw-op op each analyzes to.  Each takes one  >    predicate (a condition, as for if: nonzero is true).  warp-ballot gives a uint mask, bit L set iff lane  >    L's predicate holds; warp-any? / warp-all? give a 0 / 1 int, like a comparison.


---
### DEFUN `ANALYZE-212-VOTE-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (warp-ballot pred) / (warp-any? pred) / (warp-all? pred) (endeavour 212).  >    PRED is a condition under if's rule: a comparison, or any integer scalar read as nonzero-is-true (Crisp's  >    comparisons are 0 / 1 ints).  A float is refused.  The vote is a warp collective, checked exactly as a  >    shuffle is (%shuffle-check-not-divergent: every lane must reach it, and it is recorded for loop exits  >    and call sites).  warp-ballot's uint holds 32 lanes, so a profile whose warp is wider is refused  >    (Chris, 2026-11-10); on PTX the warp is 32 by architecture.


---
### DEFUN `%185-REGISTER-MATH-OP-ANALYZERS`

  > Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language  >    and :crisp.compiler.  Called from register-ops-analyzers.  >    Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.  >    Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.  >    Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE, and analyze-225-const-table-ref  >    under %225-CONST-TABLE-REF, and analyze-225-fft under FFT! / IFFT!.


---
### DEFUN `ANALYZE-185-BIT-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes ash / logand / logior / logxor / lognot / popcount (endeavour 185 P2).


---
### DEFUN `%185-TRUNC-REM-EXPANSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 185: the pre-185 analyze-mod-expression body, kept for INTEGER rem.  >    Analyzes (rem x y) as  Expands to (- x (* (/ x y) y)) with x and y bound  >    to gensyms first, then delegates to analyze-expression.  Works for any  >    numeric type via the standard +/-/*/ analyzers.


---
### DEFUN `%185-REM-OR-MOD`
- **Args**: `(EXPR ENV CONTEXT LOCATION MODE)`

  > Shared analyzer for (rem x y) / (mod x y), MODE :rem or :mod (endeavour 185).


---
### DEFPARAMETER `+193-DIE-ID-FORMS+`

  > Endeavour 193.  What the CAS winner writes into words 1 and 2 of the die record: the linear  >    workgroup id and the linear local id.


---
### DEFUN `ANALYZE-DIE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 193.  (die) or (die "message").  The message must be a compile-time string: the  >    die record carries only a site id, which the metadata maps back to file, line and message.  >    Marks the function being compiled as may-die (this is what --single-pass relies on, and what  >    catches a die produced by a user macro).  Phase B: records the site's file and line, and  >    carries the group/local id expressions as the call's argument nodes.


---
### DEFUN `%193-LOG-KIND`
- **Args**: `(TYPE)`

  > Endeavour 193.  The log's decoding kind for a scalar Crisp TYPE, or NIL (not loggable).


---
### DEFUN `ANALYZE-LOG-MESSAGE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 193.  (%193-log-message arg ...) -- what r-t-output expands to under --logging-output.  >    Compile-time strings stay in the site table; every other argument must be a scalar, and is  >    carried as an argument node after the two id nodes (the writer's group and local ids).


---
### DEFUN `%219-REFUSE-FLOAT-CONDITION`
- **Args**: `(NODE WHAT LOCATION)`

  > Endeavour 219 (D-219-2, BUG 164): a float is not a condition.  Errors when NODE's type is a float  >    category; WHAT names the form for the message ("if", "not", ...).


---
### DEFUN `%219-TRUTH-OPERAND`
- **Args**: `(EXPR ENV CONTEXT LOCATION WHAT)`

  > Endeavour 219: analyzes the single operand of (WHAT x) -- not / to-bool -- as a truth value: a bool  >    or an integer.  A literal NIL is false.  Returns (values node type).


---
### DEFUN `ANALYZE-NOT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 219: (not x) -- x is a bool or an integer read as nonzero-is-true; the result is a bool.  >    It IS (= x 0) (D-219-4), reusing the comparison's node, codegen and zero gradient.


---
### DEFUN `ANALYZE-TO-BOOL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 219 (D-219-3): (to-bool x) -- the explicit int -> bool conversion, (!= x 0) typed bool.  >    A float is refused like a float condition: write the comparison.


---
### DEFUN `REGISTER-BOOL-ANALYZERS`

  > Endeavour 219: registers NOT (CL:NOT -- :crisp-language imports it from CL) and TO-BOOL.  >    Called at the end of register-ops-analyzers.


---
### DEFUN `REGISTER-OPS-ANALYZERS`

  > Registers all expression analyzer functions.  > Redefined for 082-atomics to add atomic RMW op analyzers.  > Endeavor 109: adds mod / rem under both :crisp-language and :crisp.compiler.


---
### DEFPARAMETER `*GRID-ATOMIC-OPERATOR-MAP*`

  > Operators grid-reduce-atomic! accepts, and the native atomic each lowers to.  The hardware  >    provides exactly these three; anything else has no single-instruction form.


---
### DEFUN `%REDUCE-WARP-CHECK-ACTIVE-THREADS`
- **Args**: `(ACTIVE-THREADS)`

  > Refuses a LITERAL active-threads wider than the warp it reduces.  A runtime value is left  >    alone -- same split as 173's D5 xor-mask rule, where a literal mask is checked and a runtime  >    one is the reduction idiom.  The design doc calls this case undefined behaviour; there is no  >    reason to leave it undefined when the value is right there at compile time, and a silently  >    wrong sum is the worst of the available outcomes.


---
### DEFUN `%ANALYZE-WARP-COLLECTIVE-CHECK`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%warp-collective-check "name") -- runs D6 and emits nothing.


---
### DEFUN `%175-APPLY-BINOP`
- **Args**: `(FN A B)`

  > The form applying binop FN to A and B.  A LITERAL #'op is inlined as a DIRECT call rather  >    than emitted as (funcall #'op a b) -- two reasons, the second decisive:  >   >      * a direct call is simply better code than an indirect one through a function value;  >      * FUNCALL IS NOT DIFFERENTIABLE.  The AD walk refuses it ("Function FUNCALL is not  >        differentiable"), so a reduction emitting funcall cannot be differentiated at all --  >        whereas (+ a b) is differentiated by the ordinary arithmetic rules.  >   >    A non-literal FN (a variable holding a function value) still goes through funcall and is  >    still not differentiable; that is a genuine AD gap, not something this can paper over.


---
### DEFUN `%175-APPLY-UNOP`
- **Args**: `(FN A)`

  > The form applying unary FN to A.  A LITERAL #'op becomes a DIRECT call, for the same two  >    reasons %175-apply-binop does it: a direct call is better code, and FUNCALL IS NOT  >    DIFFERENTIABLE -- the AD walk refuses it outright.


---
### DEFUN `%REDUCE-WARP-EXPAND`
- **Args**: `(EXPR)`

  > Forward lowering of (reduce-warp FN VAR IDENTITY &optional ACTIVE-THREADS).  >    A plain function rather than a macro: keeping the construct unexpanded is what lets the VJP  >    registry see it (BUG 081).


---
### DEFPARAMETER `*176-GRID-REDUCE-STRATEGIES*`

  > Endeavour 176.  grid-reduce!'s strategies: the :strategy keyword, the construct it becomes, and the  >    keys that construct accepts (:strategy itself is consumed by grid-reduce!).


---
### DEFMACRO `GRID-REDUCE!`
- **Args**: `(&WHOLE FORM &REST ARGS)`

  > (grid-reduce! fn var identity return-cell &key strategy message ...): a grid-wide reduction of VAR with  >    binop FN and IDENTITY into RETURN-CELL.  Phase 1 is reduce-workgroup; Phase 2 is :strategy -- :atomic,  >    :cas or :last-man-standing (the default).  Scratch is implicit unless passed.  See %grid-reduce!-expand.


---
### DEFUN `%REDUCE-VEC-PARTIAL-NAME`
- **Args**: `(VEC OUT PKG)`

  > Endeavour 178.  The DETERMINISTIC name of reduce-vec's per-thread partial, e.g. DATA-INTO-OUT.  >    Deterministic, never a gensym, because the implicit scratch grid-reduce! allocates is named after  >    the variable it reduces (%implicit-scratch-binding-name), and Pass 1 and Pass 2 must agree on that  >    name.  Naming it after the vector AND the result cell keeps two reduce-vec calls in one kernel --  >    a sum and a max of the same vector, say -- from sharing scratch, and names the buffers readably in  >    the generated host code.


---
### DEFUN `%REDUCE-VEC-EXPAND`
- **Args**: `(FORM)`

  > Endeavour 178.  The expansion of (reduce-vec FN VEC IDENTITY OUT-CELL &key STRATEGY ...):  >   >      (let ((P IDENTITY))  >        (%check-reduce-vec-element :reduce-vec VEC P)  >        (loop-vector-stride VEC (I) (set! P (FN P (~ VEC I))))  >        (grid-reduce! FN P IDENTITY OUT-CELL :strategy STRATEGY ...scratch keys...))  >   >    A literal #'op is applied directly (%175-apply-binop), so the fold is differentiable.  Refuses a  >    multi-variable call (out of scope), a missing argument, a non-literal or unknown strategy (there is  >    no second stage: it needs a second kernel launch) and a key the strategy does not use -- naming  >    reduce-vec rather than leaving grid-reduce! to name itself.  The default strategy is  >    :last-man-standing, as for grid-reduce!.  >    Endeavour 180: :unroll V is the loop's, not grid-reduce!'s -- it becomes (declare (unroll V)) at  >    the head of the loop-vector-stride body, which validates V.  Without it the loop gets the  >    loop-vector-stride stream default.


---
### DEFMACRO `REDUCE-VEC`
- **Args**: `(&WHOLE FORM &REST ARGS)`

  > (reduce-vec fn vec identity out-cell &key strategy message ...): reduce every element of the rank-1  >    VEC with binop FN and IDENTITY into OUT-CELL.  Each thread grid-strides VEC into a private partial;  >    the partials go through grid-reduce! with :strategy (:atomic, :cas or :last-man-standing, the  >    default) and the same optional scratch keys.  See %reduce-vec-expand.


---
### DEFUN `%ANALYZE-CHECK-REDUCE-VEC-ELEMENT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%check-reduce-vec-element OP-NAME VEC PARTIAL), which reduce-vec's expansion carries.  >    VEC must be rank 1 (reduce-vec does not flatten matrices or tensors), and its element type must be  >    the identity's -- the partial is seeded with the identity and folded with the elements, and the  >    implicit scratch is typed from the identity, so a mismatch would reduce through mistyped memory.  >    Emits nothing.


---
### DEFUN `%FUNCTION-FORM-P`
- **Args**: `(X)`

  > T when X is #'f, i.e. (function f).


---
### DEFUN `%REDUCTION-CALL-SHAPE`
- **Args**: `(FORM)`

  > Endeavour 176.  :independent when FORM's first argument is a list of clauses; :dependent when it is  >    #'f followed by a list of clauses; :single otherwise.  Decided by shape alone, so it works in every  >    pass, before anything is analyzed.


---
### DEFUN `%INDEPENDENT-REDUCTION-FORM-P`
- **Args**: `(FORM)`

  > T when FORM is an independent reduce-warp / reduce-workgroup / grid-reduce! call.


---
### DEFUN `%INDEPENDENT-REDUCTION-EXPAND`
- **Args**: `(FORM)`

  > Endeavour 176 Phase 2a.  An independent reduction FORM as a PROGN of single-variable calls of the same  >    operator (same symbol, so same package), one per clause.  Validates first: each clause's shape and  >    keys, the call's keys, and that no variable appears in two clauses.  The per-reduction arguments --  >    reduce-warp's ACTIVE-THREADS, the call's :strategy / :message -- go to every single call.


---
### DEFPARAMETER `*176-INDEPENDENT-FORMS*`

  > Endeavour 176.  For each construct with an independent form: the clause's positional length, the keys a  >    clause may carry (per-variable resources), and the keys the call may carry (per-reduction).


---
### DEFUN `%CLAUSE-KEY`
- **Args**: `(CLAUSE MIN-LEN KEY)`

  > The value of KEY among CLAUSE's keywords (after its MIN-LEN positional elements), or NIL.


---
### DEFUN `%FUSED-REDUCE-WARP-FORM`
- **Args**: `(EXPR)`

  > Endeavour 176 Phase 2b.  An independent reduce-warp as ONE butterfly: per iteration, every clause's  >    variable is combined with its shuffle partner.  Same steps as %reduce-warp-expand, k variables at once;  >    ACTIVE-THREADS applies to every clause (its lanes past the count take that clause's identity).


---
### DEFUN `%FUSED-REDUCE-WORKGROUP-FORM`
- **Args**: `(EXPR &OPTIONAL ENV CONTEXT LOCATION)`

  > Endeavour 176 Phase 2b.  An independent reduce-workgroup as ONE sweep: a fused warp reduction of every  >    clause, one barrier, one halving loop that combines every clause's per-warp partials, one read-back,  >    and one leader block for every :return-vec -- %reduce-workgroup-expand's steps, k variables at once.  >    A clause without :local-scratch-vec gets implicit scratch typed from ITS identity (a LET around the  >    whole form, deterministic names, so the Pass-1 scan and the analyzer see the same buffers).  With ENV  >    (the analyzer) each implicitly-scratched clause's identity is also checked against its variable.


---
### DEFUN `%ANALYZE-CHECK-REDUCTION-IDENTITY`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (%check-reduction-identity OP-NAME VAR IDENTITY TYPE): the identity-vs-variable type check  >    for a fused grid-reduce!, whose macro expansion has no environment to do it in.  Emits nothing.


---
### DEFUN `%181-STRIDED-SWEEP-FORM`
- **Args**: `(LID NG LS FOLD-AT)`

  > Endeavour 181.  Last-man's final sweep, run by every thread of the elected workgroup: thread LID folds  >    partials LID, LID+LS, LID+2*LS, ... below NG into accumulator(s) the caller has bound to the IDENTITY,  >    so one workgroup of LS threads covers any number of workgroups.  LID, NG and LS are symbols bound to  >    ints.  FOLD-AT is called with the symbol holding the partial index P and returns a LIST of the forms  >    that fold partial P in (spliced into the guarding WHEN).  >   >    A COUNTED loop over ceil(NG/LS) strides with a closed-form index -- not a loop-carried P -- keeps the  >    AD pass out of it (compare BUG 103/105), and the trip count is uniform (NG and LS are the same in  >    every thread), hence dotimes+.  The fold order is fixed by (NG, LS) alone, so last-man stays  >    reproducible.  >   >    The first partial is folded by the loop like every other, NOT read into the accumulator before it as  >    the pre-181 one-pass sweep did.  Seeding with (if (< lid ng) (~ gv lid) identity) and then looping  >    compiled to correct LLVM IR (checked at -O3) that BMG executed wrongly: the seed was dropped, in some  >    specs and not others depending on unrelated code shape, while the loop's own folds were never wrong.  >    Same signature as BUG 030 (IGC).  See tests/spec/181-last-man-sweep/last-man-sweep.md, D2.


---
### DEFUN `%GRID-REDUCE-REFUSE`
- **Args**: `(FMT &REST ARGS)`

  > Signals a grid-reduce! compile error whose message is FMT applied to ARGS.


---
### DEFUN `%FUSED-GRID-REDUCE-CHECK-KEYS`
- **Args**: `(STRATEGY REST CLAUSES)`

  > Refuses a :strategy that is not a compile-time keyword or not one of :atomic / :cas /  >    :last-man-standing, then any call-level key in REST or clause-level key in CLAUSES that STRATEGY  >    does not use.


---
### DEFUN `%FUSED-GRID-REDUCE-ATOMIC-FORM`
- **Args**: `(STRATEGY CLAUSES RWG)`

  > :atomic / :cas -- ONE fused workgroup reduction of every clause, then one leader thread applying each  >    clause's hardware atomic (:atomic) or CAS loop (:cas) to its return cell.  :atomic refuses an operator  >    with no native atomic.


---
### DEFUN `%LAST-WORKGROUP-TICKET-FORM`
- **Args**: `(COUNTER FLAG TOTAL-GROUPS)`

  > Endeavour 227.  The 'last workgroup standing' ticket, run by thread 0 of each workgroup: draw a ticket  >    from the global COUNTER cell and set the local FLAG cell to 1u when it is the last one, TOTAL-GROUPS  >    minus 1 (a uint form), else 0u.  atomic-add! yields the value BEFORE the addition, so exactly one  >    workgroup in the grid draws TOTAL-GROUPS - 1 (verified on hardware, not assumed).  Shared by  >    grid-reduce!'s three last-man lowerings and when-is-last-workgroup -- one copy of the subtle part.


---
### DEFUN `%FUSED-GRID-REDUCE-LAST-MAN-FORM`
- **Args**: `(CLAUSES REST RWG)`

  > :last-man-standing -- every workgroup's partial written, ONE ticket from ONE counter, ONE election  >    flag, and the last workgroup's ONE fused strided sweep writing every return cell.  Scratch the call  >    leaves out is allocated implicitly (see SUPPLY).


---
### DEFUN `%FUSED-GRID-REDUCE-FORM`
- **Args**: `(FORM)`

  > Endeavour 176 Phase 2b.  An independent grid-reduce!, lowered with its work done once for all clauses.  >    Phase 1 is ONE independent reduce-workgroup (itself fused).  Phase 2 by :strategy --  >      :atomic / :cas          one leader block applying each clause's atomic / CAS to its return cell;  >      :last-man-standing      every partial written, ONE ticket from ONE counter, ONE election flag, and  >                              the last workgroup's ONE fused sweep writing every return cell.  >    Scratch a clause or the call leaves out is implicit (typed from each identity; the shared counter and  >    flag are uint and named after the first clause's variable).  Refuses an unknown strategy, a key the  >    strategy does not use, and (for :atomic) an operator with no hardware atomic -- each with the message  >    the single-variable form gives.


---
### DEFUN `%INDEPENDENT-REDUCTION-SPLIT-FOR-AD`
- **Args**: `(FORM)`

  > Endeavour 176 Phase 2b.  The AD path's view of an independent call: the Phase-2a per-clause SPLIT, so the  >    backward walk meets only single forms with their own VJPs.  A shared :atomic-counter /  >    :election-flag-cell is DROPPED here -- the split runs one election per clause, and elections must not  >    share a counter; each single then gets its own implicit one.


---
### DEFPARAMETER `*176-DEPENDENT-FORMS*`

  > Endeavour 176.  For each construct with a dependent form: the clause's positional length (var identity,  >    plus return-cell at grid level), the keys a clause may carry, and the keys the call may carry.


---
### DEFUN `%DEPENDENT-REDUCTION-FORM-P`
- **Args**: `(FORM)`

  > T when FORM is a dependent reduce-warp / reduce-workgroup / grid-reduce! call.


---
### DEFUN `%DEPENDENT-REDUCTION-VALIDATE`
- **Args**: `(FORM)`

  > Endeavour 176 Phase 3.  Validate a dependent call FORM: the call's own arguments, each clause's shape and  >    keys, and that no variable appears in two clauses.  Returns the clause list.


---
### DEFUN `%COMBINER-CALL`
- **Args**: `(COMBINER ARGS)`

  > The form calling COMBINER on ARGS: a direct call for a literal #'f (better code, and FUNCALL is not  >    differentiable), else FUNCALL -- as %175-apply-binop does for the two-argument case.


---
### DEFUN `%CHECK-DEPENDENT-COMBINER`
- **Args**: `(OP-NAME COMBINER CLAUSES ENV CONTEXT LOCATION)`

  > Endeavour 176 Phase 3.  A literal #'COMBINER must have a signature #'(T1..Tk T1..Tk => T1..Tk) where Ti is  >    the type of clause i's variable -- state A then state B, each in clause order.  Refused otherwise,  >    showing the signature the clauses need and the one(s) the combiner has.  An unknown function is left  >    for the ordinary call analysis to report.


---
### DEFUN `%FUSED-REDUCE-WARP-DEPENDENT-FORM`
- **Args**: `(EXPR)`

  > Endeavour 176 Phase 3.  A dependent reduce-warp as one butterfly: per iteration, every variable is  >    shuffled, then the combiner is called ONCE with (partner's state, own state) and its k results replace  >    the state.  ACTIVE-THREADS gives lanes past the count the IDENTITY STATE.


---
### DEFUN `%FUSED-REDUCE-WORKGROUP-DEPENDENT-FORM`
- **Args**: `(EXPR &OPTIONAL ENV CONTEXT LOCATION)`

  > Endeavour 176 Phase 3.  A dependent reduce-workgroup: a dependent reduce-warp, every variable's per-warp  >    partial written to its own scratch, one barrier, one halving loop whose step calls the combiner ONCE on  >    (own partials, partner partials), one read-back, one leader block for every :return-vec.  Implicit  >    scratch per clause is typed from its identity (with ENV, also checked against the variable).


---
### DEFUN `%FUSED-GRID-REDUCE-DEPENDENT-FORM`
- **Args**: `(FORM)`

  > Endeavour 176 Phase 3.  A dependent grid-reduce!: :last-man-standing only (:atomic and :cas commit one  >    word at a time, so they cannot keep a state together -- a Crisp limitation; packing a small state into  >    one 64-bit CAS is possible in principle).  Phase 1 is a dependent reduce-workgroup; every variable's  >    partial is written, ONE ticket from ONE counter decides the last workgroup, which runs a dependent  >    reduce-workgroup over the partials and writes every return cell.  Scratch left out is implicit.


---
### DEFVAR `*REDUCTION-VJPS*`

  > Endeavour 177.  Combiner name (a string) -> the function symbol its (declare (reduction-vjp f))  >    names.  Kept current by REGISTER-FUNCTION-SIGNATURE, which every def-function passes through: a  >    redefinition WITHOUT the declaration removes the entry, so in-process runs never see a stale one.


---
### DEFUN `%DECLARED-REDUCTION-VJP`
- **Args**: `(FORM)`

  > Endeavour 177.  The function symbol a (def-function name params . body) FORM declares as its  >    (reduction-vjp f), or NIL.  Declarations are matched by symbol NAME (either package).


---
### DEFUN `%DEPENDENT-REDUCTION-VJP`
- **Args**: `(FORM)`

  > Endeavour 177.  The reduction-vjp declared on the combiner of the dependent reduction FORM, or NIL --  >    also NIL when the combiner is not a literal #'f (a function VALUE has no declaration to find).


---
### DEFPARAMETER `*177-DIFFERENTIABLE-DEPENDENT-FORMS*`

  > Endeavour 177.  The dependent reductions whose backward is implemented.


---
### DEFUN `%REDUCTION-VJP-ADJOINT-TYPE`
- **Args**: `(TY)`

  > Endeavour 177.  The adjoint type of a clause variable of type TY, as the AD walk gives it: DOUBLE for a  >    double, FLOAT for every other scalar -- integers included (endeavour 177 Phase 0: a local's adjoint is  >    float whatever its type).  The double case follows the rule but has no measured spec yet.


---
### DEFUN `%CHECK-REDUCTION-VJP`
- **Args**: `(OP-NAME COMBINER CLAUSES ENV CONTEXT LOCATION)`

  > Endeavour 177.  If the literal #'COMBINER declares (reduction-vjp F), F must exist with the signature  >    #'(T1..Tk T1..Tk A1..Ak => A1..Ak) -- own state, result state, result adjoint => own adjoint -- where Ti  >    is clause i's variable type and Ai its adjoint type (%reduction-vjp-adjoint-type).  Refused otherwise,  >    showing the signature it must have.


---
### DEFUN `%REFUSE-DEPENDENT-AUTODIFF`
- **Args**: `(FORM)`

  > BUG 098 / endeavour 177.  The AD path meets a dependent reduction it cannot differentiate: refuse  >    LOUDLY, naming what would make it differentiable.  (KEEP "not differentiable yet": 176/errors/11  >    and 177/errors/02 match on it.)


---
### DEFUN `%GRID-REDUCE!-EXPAND`
- **Args**: `(FORM)`

  > Endeavour 176.  The expansion of grid-reduce!.  An INDEPENDENT call (a clause list) becomes a PROGN of  >    single grid-reduce! calls (%independent-reduction-expand); the dependent form is refused until Phase 3.  >    A single call (grid-reduce! FN VAR IDENTITY RETURN-CELL &key STRATEGY ...) becomes the construct STRATEGY  >    names, minus :strategy -- refusing a missing argument, a non-literal or unknown strategy, and a key the  >    chosen construct does not take.  The target is interned in the CALL's package, because the reductions  >    are distinct symbols in :crisp-language and :crisp.compiler (each registered in both).


---
### DEFUN `%194-REDUCED-VARIABLES`
- **Args**: `(EXPR)`

  > Endeavour 194: the variables a reduce-warp form EXPR leaves reduced -- VAR for a single call, the  >    second element of each clause for an independent one.  A dependent call returns NIL (not inferred).


---
### DEFUN `%ANALYZE-REDUCE-WARP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for reduce-warp -- expands and delegates.  176: an independent call is lowered fused  >    (%fused-reduce-warp-form); a dependent call has its combiner checked against the clauses and is lowered  >    fused (%fused-reduce-warp-dependent-form).  Every dependent form reaches this analyzer, so the  >    combiner check covers reduce-workgroup and grid-reduce! too.  >    Endeavour 194 (D3): after the butterfly every lane of the warp holds the same value, so each reduced  >    variable is :warp-uniform afterwards -- :uniform stays :uniform.  reduce-warp is itself refused in  >    lane-divergent code, so the butterfly always completes.


---
### DEFUN `%REDUCE-WORKGROUP-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering of (reduce-workgroup FN VAR IDENTITY &key ...).  A plain function, not a  >    macro: as a macro this expanded inside anf-transform and the backward walk never saw the  >    construct.  The analyzer below calls it; the VJP registry sees the unexpanded form.


---
### DEFPARAMETER `*176-IMPLICIT-SCRATCH-SPECS*`

  > Endeavour 176.  For each reduction Crisp can supply scratch for: the operator's name, how many  >    leading elements of the form (operator included) are positional, and the scratch keys Crisp  >    allocates when the caller leaves them out, in the order they are bound.


---
### DEFUN `%IMPLICIT-SCRATCH-SPEC`
- **Args**: `(OP)`

  > The *176-implicit-scratch-specs* entry for operator symbol OP, or NIL.  Matched by name, since the  >    reductions are interned in both :crisp.compiler and :crisp-language.


---
### DEFUN `%IMPLICIT-SCRATCH-MISSING-KEYS`
- **Args**: `(EXPR)`

  > The scratch keys of reduction form EXPR that Crisp can supply and the caller left out (or passed as  >    NIL), in table order; NIL when EXPR is not such a reduction or supplies them all.  Walks the keyword  >    tail as pairs rather than with GETF, so a malformed tail is left for the expander to report.


---
### DEFUN `%SCAN-TYPE-BY-NAME`
- **Args**: `(NAME)`

  > The Crisp type symbol whose name is NAME (a string), or NIL.  Looked up in *crisp-types* so the  >    answer is the symbol the rest of the compiler uses.


---
### DEFUN `%IDENTITY-SCAN-TYPE`
- **Args**: `(FORM)`

  > Endeavour 176.  The Crisp type of identity FORM, read from the form ALONE -- no environment, since  >    this runs in the Pass-1 scan, before any variable has a type.  NIL when the type is not visible.  >   >    Recognised, mirroring the analyzer's own literal typing (analyze-expression Case 1/1.1/2):  >      integer literal                      -> int  >      float literal                        -> float   (all float literals are float)  >      suffixed literal (0ul, 1.5f, 255uc)  -> its suffix type (%try-parse-typed-literal)  >      (type-min T) (type-max T) (type-infinity T) -> T  >      (- X)                                -> the type of X  >      (to-T x)                             -> T, when T names a Crisp type


---
### DEFUN `%IMPLICIT-SCRATCH-BINDING-NAME`
- **Args**: `(VAR KEY)`

  > The DETERMINISTIC let-binding name for the scratch Crisp allocates for KEY of a reduction over VAR,  >    e.g. CONTRIB-LOCAL-SCRATCH.  Deterministic because Pass 2 finds the implicit parameter by  >    rebuilding <binding>_FROM_<fn>_<n>, so Pass 1 and Pass 2 must see the same name (a gensym would  >    differ).  It also names the buffer readably in the generated host code.


---
### DEFUN `%IMPLICIT-SCRATCH-ALLOC-FORM`
- **Args**: `(KEY ELEM-TYPE)`

  > The allocation form for scratch KEY: the same forms a caller writes by hand (see 175/25).  The  >    global partials are sized :match-num-workgroups, one slot per workgroup -- last-man's workgroup g  >    writes slot g, and since 181 its final sweep is strided, so the group count is no longer capped at  >    the local size (which is what made the pre-181 :match-workgroup-size enough).


---
### DEFUN `%IMPLICIT-SCRATCH-FORM`
- **Args**: `(EXPR ELEM-TYPE)`

  > Endeavour 176.  Reduction form EXPR with its missing scratch supplied: a LET binding each missing  >    buffer, around EXPR with the corresponding keys appended (any NIL-valued copy of such a key removed).  >    Used by BOTH the Pass-1 scan-operator methods and the analyzers, so the two passes see the same form  >    (and the same scratch order).


---
### DEFUN `%SCAN-REDUCTION-MAYBE-IMPLICIT`
- **Args**: `(OP ARGS NEXT)`

  > Pass 1.  An independent or dependent reduce-workgroup is scanned as its fused form (the same form the  >    analyzer sees).  Otherwise scan the implicit-scratch form of reduction (OP . ARGS) when Crisp will  >    supply its scratch, or call NEXT (the default scan).


---
### DEFUN `%CHECK-IDENTITY-MATCHES-VARIABLE`
- **Args**: `(OP-NAME VAR IDENTITY ELEM-TYPE ENV CONTEXT LOCATION)`

  > Endeavour 176.  With implicit scratch the scratch is typed from the IDENTITY, so a variable of a  >    different type would be reduced through mistyped scratch.  Refuse it, naming the fix.


---
### DEFUN `%ANALYZE-REDUCTION-MAYBE-IMPLICIT`
- **Args**: `(EXPR ENV CONTEXT LOCATION EXPANDER)`

  > Endeavour 176.  Analyze reduction EXPR: an independent or dependent reduce-workgroup FUSED (with its  >    identity checks); otherwise supply its scratch when the caller left it out, else analyze  >    (EXPANDER EXPR) as before.


---
### DEFUN `%ANALYZE-REDUCE-WORKGROUP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for reduce-workgroup -- expands and delegates, supplying implicit scratch (176).  Being an  >    ANALYZED form rather than a macro is what keeps the construct visible to the autodiff walk.


---
### DEFUN `%REDUCTION-IDENTITY-VALUE`
- **Args**: `(FORM)`

  > Endeavour 179.  The compile-time value of reduction identity FORM, for the metacrisp: a number,  >    :infinity / :-infinity, or NIL when Crisp cannot see a constant.  Recognises a numeric literal,  >    a suffixed literal (0ul, 1.5f), (type-min T), (type-max T), (type-infinity T) and (- X).  >    Infinity is a keyword because SBCL cannot print it readably.


---
### DEFUN `%NOTE-REDUCTION-LAUNCH-INIT`
- **Args**: `(OP RETURN-CELL IDENTITY)`

  > Endeavour 179.  Records that RETURN-CELL, a reduction's return cell, must hold IDENTITY before every  >    launch -- true of :atomic and :cas, which combine INTO it, and which cannot initialise it themselves  >    (knowing who is first would need a grid-wide sync).  Recorded against the kernel being compiled,  >    for generate-declared-signature to emit as :launch-init.  Only a kernel's own parameter can be  >    described in the metacrisp; anything else is logged as a warning, because a host that launches the  >    kernel twice must then reset that cell without being told.


---
### DEFUN `%GRID-ATOMIC-OP-NAME`
- **Args**: `(FN)`

  > The atomic operator name for a literal #'op, or NIL if OP has no hardware atomic.


---
### DEFUN `%GRID-REDUCE-ATOMIC-PARTS`
- **Args**: `(EXPR)`

  > Destructures (grid-reduce-atomic! FN VAR IDENTITY RETURN-VEC &key ...).  >    Returns (values fn var identity return-vec scratch).


---
### DEFUN `%GRID-REDUCE-ATOMIC-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what  >    lets the VJP registry see it (see the section header).


---
### DEFUN `%ANALYZE-GRID-REDUCE-ATOMIC`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for grid-reduce-atomic! -- expands and delegates, supplying implicit scratch (176).


---
### DEFUN `%175-MINMAX-EXPAND`
- **Args**: `(EXPR WHICH LOCATION)`

  > Expands (min a b) / (max a b) into a single-evaluation comparison.  >    WHICH is :min or :max.  More operands fold left, (max (max a b) c) (BUG 127) -- the CALL form only:  >    #'max passed to a reduction is applied by %175-apply-binop with exactly two arguments.


---
### DEFUN `%ANALYZE-MIN-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (min a b) -- expands to a comparison and delegates.  >    Endeavour 206: refuses microfloat codes first.


---
### DEFUN `%ANALYZE-MAX-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for (max a b) -- expands to a comparison and delegates.  >    Endeavour 206: refuses microfloat codes first.


---
### DEFUN `%GRID-REDUCE-LAST-MAN-PARTS`
- **Args**: `(EXPR)`

  > Destructures (grid-reduce-last-man! FN VAR IDENTITY RETURN-VEC &key ...).  >    Returns (values fn var identity return-vec local global counter flag).


---
### DEFUN `%GRID-REDUCE-LAST-MAN-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what  >    lets the VJP registry see it (BUG 073/077/081).


---
### DEFUN `%ANALYZE-GRID-REDUCE-LAST-MAN`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for grid-reduce-last-man! -- expands and delegates, supplying implicit scratch (176).


---
### DEFUN `%GRID-REDUCE-SECOND-STAGE-PARTS`
- **Args**: `(EXPR)`

  > Destructures (grid-reduce-second-stage! FN VAR IDENTITY IN-VEC RETURN-VEC &key ...).  >    Returns (values fn var identity in-vec return-vec local-scratch-vec).


---
### DEFUN `%GRID-REDUCE-SECOND-STAGE-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering.  A plain function, not a macro -- see the header.


---
### DEFUN `%ANALYZE-GRID-REDUCE-SECOND-STAGE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for grid-reduce-second-stage! -- expands and delegates, supplying implicit scratch (176).


---
### DEFUN `%GRID-REDUCE-CAS-PARTS`
- **Args**: `(EXPR)`

  > Destructures (grid-reduce-cas! FN VAR IDENTITY RETURN-VEC &key ...).  >    Returns (values fn var identity return-vec local-scratch-vec).


---
### DEFUN `%GRID-REDUCE-CAS-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what  >    lets the VJP registry see it (BUG 073/077/081).


---
### DEFUN `%ANALYZE-GRID-REDUCE-CAS`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for grid-reduce-cas! -- expands and delegates, supplying implicit scratch (176).


---
### DEFUN `ANALYZE-ATOMIC-CAS!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (atomic-cas! target expected desired).  >    The target is analysed in :write mode so an &out parameter can be a CAS target -- the read is  >    part of the write, exactly as for the other atomics and for set!.


---
### DEFUN `%ANALYZE-ATOMIC-CAS-OK!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (%atomic-cas-ok! target expected desired) -- a CAS yielding the SUCCESS FLAG as an int.  >   >    COMPILER-INTERNAL, and named with a leading % to say so.  It exists because a bounded retry  >    loop cannot correctly derive success from the returned old value: that test is numeric where  >    CAS is bitwise, so a +0.0/-0.0 transition reads as success and loses the update.  Exposing the  >    flag LLVM already computed is cheaper and exactly right.


---
### DEFUN `%ATOMIC-BINOP-PARTS`
- **Args**: `(EXPR)`

  > Destructures (atomic-binop! LOCATION BINOP-F ARG).  Returns (values location fn arg).


---
### DEFUN `%ATOMIC-BINOP-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering: a bounded CAS retry loop that returns the prior value.  >    Endeavour 184: the loop LEAVES on success with (return-from-loop).  Before 184 it was a dotimes+  >    guarded by (when (= done 0) ...), so every contender ran all global-size + 1 iterations even when it  >    won on the first try.  It is a plain dotimes now: a + loop promises a uniform trip count, which an  >    early exit breaks (184 D2) -- and it always runs inside per-thread code anyway.


---
### DEFUN `%ANALYZE-ATOMIC-BINOP!`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for atomic-binop! -- expands to the bounded CAS loop and delegates.


---
### DEFUN `%ATOMIC-OP-PARTS`
- **Args**: `(EXPR)`

  > Destructures (atomic-op! LOCATION OP-F).  Returns (values location fn).


---
### DEFUN `%ATOMIC-OP-EXPAND`
- **Args**: `(EXPR)`

  > The forward lowering: a bounded CAS retry loop returning the prior value.  >    Mirrors %atomic-binop-expand exactly, minus the value argument -- including 184's early exit.


---
### DEFUN `%ANALYZE-ATOMIC-OP!`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzer for atomic-op! -- expands to the bounded CAS loop and delegates.


---
### DEFUN `%LBS-VALUE-TYPE-OR-REFUSE`
- **Args**: `(NODE WHAT LOCATION)`

  > Endeavour 201.  NODE's single value type when it is one look-back-scan carries in a status word  >    (uint, int, float); otherwise a compiler error naming WHAT.


---
### DEFUN `ANALYZE-LBS-TO-BITS`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 201.  (%lbs-to-bits V) -> uint: V's 32 bits.  uint is itself; int and float are bitcast.


---
### DEFUN `ANALYZE-LBS-FROM-BITS`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 201.  (%lbs-from-bits WITNESS BITS) -> BITS (a uint) reinterpreted as WITNESS's type.  The  >    look-back-scan macro cannot see types; WITNESS (the scan's VALUE) supplies one.  WITNESS is analyzed  >    only for its type -- it is a variable reference, so nothing is evaluated twice.


---
### DEFUN `ANALYZE-LBS-INTEGER-ADJOINT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 201, phase 1.  (%look-back-scan-integer-only V), emitted by look-back-scan's VJP into the  >    backward kernel.  An integer scan is gradient-inert and this is a no-op read of V; a FLOAT scan has a  >    real adjoint (a scan in the opposite tile order) that phase 1 does not emit, so refuse rather than  >    return a silently zero gradient.


---
### DEFUN `%CAST-NODE`
- **Args**: `(NODE TO-TYPE LOCATION)`

  > NODE as a value cast to TO-TYPE, or NODE itself when it already has that type.


---
### DEFUN `%WIDEN-NODE`
- **Args**: `(NODE ACCUM LOCATION)`

  > NODE at ACCUM's underlying primitive, extended according to NODE's own signedness.


---
### DEFUN `ANALYZE-ACCUM-OP`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (*! a b), (+! a b), (-! a b).  With a declared accumulator both operands widen by their own  >    signedness and the op runs at the accumulator's width.  There is no widening add instruction: PTX  >    has no add.wide, so sext + add IS the lowering.  Otherwise this is the plain operator (decision D6).  >    Endeavour 206: a microfloat block is refused.


---
### DEFUN `ANALYZE-WIDEN`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (widen x): x at its accumulator type, keeping its scale.  The identity on the basic types.


---
### DEFUN `ANALYZE-TO-SAT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (to-sat T x): float X rounded to nearest, ties to even, then saturated to integer type T, with NaN  >    going to 0.


---
### DEFUN `%CHECK-QINT-ARITH`
- **Args**: `(OP LEFT-TYPE RIGHT-TYPE LOCATION)`

  > Refuses a plain arithmetic operator on quantized values.  Only accumulators add and subtract, and  >    only with themselves.  Internal lowering is unaffected: it works on the underlying primitive.  >    Endeavour 206: also refuses plain arithmetic on microfloat codes.


---
### DEFUN `%REFUSE-FLOAT-INTO-QINT`
- **Args**: `(TARGET SOURCE-TYPE LOCATION)`

  > A raw cast applies no scale, so a float source would silently truncate.


---
### DEFUN `%QINT-FLOAT-OPERAND`
- **Args**: `(NODE WHAT OP LOCATION)`

  > NODE, which must be float-typed, at a width to-sat takes: half widens to float.


---
### DEFUN `%QINT-ROUND-NODE`
- **Args**: `(TARGET VALUE LOCATION)`

  > VALUE rounded to nearest, ties to even, and saturated to the integer TARGET.


---
### DEFUN `%QINT-NARROW-NODE`
- **Args**: `(TARGET ACC MULTIPLIER OP LOCATION)`

  > round(ACC * MULTIPLIER), saturated to TARGET.  The product is taken in float: an int32 accumulator  >    above 2^24 loses low bits there, but saturating to 8 bits leaves far more precision than a code  >    needs, so only a value within a few ulps of a tie could round differently.


---
### DEFUN `ANALYZE-TO-QINT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (to-q x) is the raw cast, (to q x).  (to-q x scale) is round(x / scale), saturating, for a float x.  >    (to-q acc multiplier) is round(acc * multiplier), saturating, for an accumulator of any qint.


---
### DEFUN `ANALYZE-SCALED-FLOAT-CAST`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (to-float q scale) is scale * q, at the scale's type.  Every other float cast is the ordinary one,  >    except that a quantized value is refused: a cast without a scale would silently drop it.  >    Endeavour 206: (to-float w i) on a microfloat block is the decoded, scaled element i.


---
### DEFUN `ANALYZE-TO-Q-NARROW`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%to-q-narrow Q X M): compiler-made, from (to-Q D M) as a store source.  X is one element of an  >    accumulator.  The accumulator keeps its fields at the primitive, so X is a plain integer here.


---
### DEFUN `ANALYZE-Q-RAW-FLOAT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%q-raw-float X LIKE): compiler-made by the backward rules.  X's value at LIKE's float type, with no  >    scale.  A non-scalar X is left alone, so a basic-type (*! vec vec) keeps its old backward.


---
### DEFUN `%QINT-RANGE`
- **Args**: `(TARGET)`

  > (values LO HI), the integers TARGET can hold.


---
### DEFUN `ANALYZE-Q-STE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%q-ste KIND Q X Y): the straight-through estimate of d(to-Q X Y) / dX (KIND :value) or / dY (KIND  >    :scale).  The backward walk has no types, and which rule applies depends on whether X is an  >    accumulator, so it emits this and the choice happens here.  Both operands are ANF atoms, which makes  >    analyzing them again safe.  Zero on the rails: a saturated value no longer follows its input.


---
### DEFUN `%REGISTER-ACCUM-ANALYZERS`

  > Registers the endeavour 203 and 205 analyzers by name in both packages, and forgets the last  >    compile's quantized types.  >    Endeavour 206: also the microfloat blocks and their forms.


---
### DEFUN `%MF-BLOCK-OF`
- **Args**: `(FORM ENV CONTEXT LOCATION)`

  > Endeavour 206.  The type of FORM when it is a microfloat block, else NIL.  Analysis errors mean it is  >    not one: the ordinary path reports them.


---
### DEFUN `%MF-SYM`
- **Args**: `(FMT &REST ARGS)`

  > Endeavour 206.  The :crisp-language symbol named by FORMAT of FMT and ARGS.


---
### DEFUN `%MF-REFUSE-CODE-COMPARE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 206: min and max refuse microfloat codes.  Codes from different blocks have different  >    scales, so comparing them means nothing.


---
### DEFUN `ANALYZE-MF-BLOCK-SCALE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%mf-block-scale NAME X FIRST): the decoded scale of the block starting at FIRST.  A form of its own  >    because the backward walk treats it as a constant: a straight-through estimate has no scale term.


---
### DEFUN `ANALYZE-MF-STE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (%mf-ste NAME X SV): X through the block format at scale SV.  The backward walk passes X's adjoint  >    straight through, which is why this is a form and not a plain call.


---
### DEFPARAMETER `*224-STRUCT-OPERATOR-WORDS*`

  > Endeavour 224: operator / math function name -> the word in S-<WORD>, the function an operation  >    on a struct S calls.  Unary - is S-NEG.


---
### DEFUN `%224-STRUCT-FAMILY`
- **Args**: `(TYPE)`

  > Endeavour 224: the family name of a STRUCT value of TYPE -- the template head of an instance  >    ((complex float), COMPLEX_FLOAT -> COMPLEX) or the struct's own name (cpl) -- or NIL when TYPE is  >    not a struct (a scalar, a record, a storage handle).


---
### DEFUN `%224-STRUCT-OPERATOR-FUNCTION`
- **Args**: `(FAMILY WORD KINDS)`

  > Endeavour 224: the symbol of the function an operation WORD on FAMILY calls, given the operand  >    KINDS (:struct / :scalar per operand): S-WORD, S-WORD-SCALAR (struct, scalar), S-SCALAR-WORD  >    (scalar, struct).  Found in crisp-language, where the prelude and user code are read; NIL if no  >    such symbol has been read.


---
### DEFUN `%224-TRY-STRUCT-OPERATOR`
- **Args**: `(OP EXPR ENV CONTEXT LOCATION)`

  > Endeavour 224: when an operand of EXPR = (OP args..) is a struct, the semantic node of the call  >    the operation stands for (see *224-struct-operator-words*); NIL otherwise, so OP's own analyzer  >    runs.  A longer (+ a b c) folds left into (+ (+ a b) c).


---
### DEFVAR `*224-OPERATOR-WRAPPERS*`

  > Endeavour 224: analyzer key -> the struct-dispatching wrapper installed for it, so a repeated  >    initialize-compiler never wraps a wrapper.


---
### DEFUN `%224-INSTALL-STRUCT-OPERATOR-DISPATCH`

  > Endeavour 224: wraps the *expression-analyzers* entry of every operator and math function in  >    *224-struct-operator-words* (each key, any package) so a struct operand dispatches to its  >    S-<word> function (%224-try-struct-operator).  The operator's own analyzer runs FIRST and the  >    dispatch only when it signals -- analyzing the operands up front would double the work at every  >    nesting level of an arithmetic expression.


---
### DEFVAR `*225-SCRATCH-TILES*`

  > Endeavour 225: (FUNCTION . TILE-SYMBOL) -> plist (:n N :elem ELEM-TYPE :layout :aos|:soa  >    :address-space AS) for each scratch tile a function binds, recorded by the scratch analyzers.  >    fft! reads its tile's compile-time length here: a scratch tile's TYPE does not carry it.


---
### DEFVAR `*225-FFT-COUNTER*`

  > Endeavour 225: fresh-name counter for fft! expansions.


---
### DEFVAR `*225-SCAN-SOA-TILES*`

  > Endeavour 225 step 4: Pass 1's record of the scratch SOA tiles, (fn . binding) -> (STRUCT-TYPE N),  >    from (%soa-over-scratch STRUCT-TYPE AS N storage).  *scratch-tile-dims* sees only an soa tile's  >    ulong words, not its element type.


---
### DEFPARAMETER `*225-FFT-MAX-RADIX*`

  > Endeavour 225: the largest radix fft! fuses its radix-2 stages into (8, 4 or 2).  A radix-2^r group  >    keeps 2^r elements per thread in registers through r stages with one barrier, where radix 2 takes r  >    barriers.  Was 2 while BUG 210 (a non-convergent barrier, duplicated by SimplifyCFG) made fused  >    stages miscompute on the BMG.


---
### DEFUN `ANALYZE-225-BIT-REVERSE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 225 (step 2): (op-bit-reverse x) -- the bits of integer X in reverse order (bit 0 swaps  >    with the top bit), the result of X's own type.  ONE instruction: llvm.bitreverse, which is PTX  >    brev.b32 / brev.b64 and SPIR-V OpBitReverse.  The radix-2 FFT's bit-reversed index of i over  >    B bits is (shift-right (op-bit-reverse i) (- width B)) -- the prelude's reverse-index.


---
### DEFUN `%225-CL`
- **Args**: `(NAME)`

  > Endeavour 225: the crisp-language symbol NAME -- the package user Crisp, and so generated Crisp, is  >    read in.


---
### DEFUN `%225-UL`
- **Args**: `(N)`

  > Endeavour 225: the Crisp ulong literal N (the symbol 5UL).


---
### DEFUN `%225-REAL-LITERAL`
- **Args**: `(X TYPE)`

  > Endeavour 225: the Crisp literal of real X as TYPE: a single-float for float, a D literal (read as  >    a full double since BUG 205) for double.


---
### DEFUN `%225-TWIDDLE-TABLES`
- **Args**: `(N INVERSE)`

  > Endeavour 225: two lists of N/2 doubles, the real and imaginary parts of w^k, k = 0 .. N/2-1, where  >    w = e^(-2 pi i/N) (or e^(+2 pi i/N) when INVERSE).  Computed in double; EXACT at the quarter turns  >    (k = 0 and k = N/4), where the rounded cos / sin would leave a 6e-17 residue.


---
### DEFUN `%225-FFT-SCALE`
- **Args**: `(N NORM INVERSE)`

  > Endeavour 225: the scale of the transform (design doc, FFT chapter, "Conventions"): for fft!  >    :backward 1, :ortho 1/sqrt(N), :forward 1/N, :none 1; ifft! :backward 1/N, :ortho 1/sqrt(N),  >    :forward 1, :none 1.


---
### DEFUN `ANALYZE-225-CONST-TABLE-REF`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 225: (%225-const-table-ref i v0 v1 ...) -- element I (a ulong) of the table of the  >    float or double LITERALS v0 v1 ..., stored as an initialized constant in the target's constant  >    address space (PTX .const, SPIR-V UniformConstant).  Internal: fft!'s twiddle tables are the user.  >    Also (%225-const-table-ref i :float|:double NAME x0 x1 ...): the x are raw Lisp reals made into  >    literals of that type here (a double keeps full precision), and NAME (a string) is the global's  >    name, so every reference to one table shares one global.


---
### DEFUN `%225-DECLARED-LOCAL-SIZE`
- **Args**: `(CONTEXT)`

  > Endeavour 225: the kernel's literal (local-size :set-to W) thread count, as %208-declared-local-size  >    gives it -- or, while a BACKWARD kernel NAME_GRAD is analyzed, its forward kernel NAME's: the  >    backward kernel's dispatch declarations are stored only after its body is analyzed, and it  >    launches with the forward's geometry (the metacrisp of both says so).  NIL when unknown.


---
### DEFUN `%225-FFT-STAGE-PLAN`
- **Args**: `(LOG2N MAX-R)`

  > Endeavour 225: how the LOG2N radix-2 stages are grouped into fused stages, as a list of stage  >    counts (each 1 .. MAX-R, MAX-R = log2 of *225-fft-max-radix*).  As many groups of MAX-R as fit; a  >    remainder of 1 borrows from the last full group so no fused stage is a lone radix-2 unless N = 2  >    or MAX-R is 1: 10 stages at radix 8 are 3 3 2 2, not 3 3 3 1.


---
### DEFUN `%225-FFT-EXCHANGE-NAME`
- **Args**: `(TILE)`

  > Endeavour 225 step 4: the DETERMINISTIC binding name of TILE's fp32 exchange buffer,  >    <TILE>-FFT-EXCHANGE in TILE's package.  Pass 1 and analysis must build the same name: codegen finds  >    the implicit parameter by rebuilding <binding>_FROM_<fn>_<n>.


---
### DEFUN `%225-16BIT-REAL-P`
- **Args**: `(TYPE)`

  > Endeavour 225 step 4: T if TYPE (a symbol, any package) names half or bfloat16.


---
### DEFUN `%225-SCAN-16BIT-ELEMENT-P`
- **Args**: `(ELEM)`

  > Endeavour 225 step 4 (Pass 1): T if a scratch tile's element type ELEM is 16-bit -- HALF /  >    BFLOAT16 itself (a planar part), (COMPLEX HALF) / (COMPLEX BFLOAT16), or the instance struct  >    COMPLEX_HALF / COMPLEX_BFLOAT16.


---
### DEFUN `%225-FFT-EXCHANGE-LET`
- **Args**: `(XCH N BODY)`

  > Endeavour 225 step 4: (let ((XCH (make-scratch-vector float 2N))) BODY) -- the one form both Pass 1  >    (with BODY nil) and analysis use, so they register and find the same scratch.


---
### DEFUN `%225-FFT-WITH-EXCHANGE`
- **Args**: `(TILE N W TYPE INVERSE SCALE RE-ACC IM-ACC)`

  > Endeavour 225 step 4: the transform of TILE (%225-fft-expansion).  A 16-bit TYPE (half / bfloat16)  >    computes in fp32 through the exchange buffer <TILE>-FFT-EXCHANGE bound around it  >    (%225-fft-exchange-let); the tile is read once (converted up) and written once (rounded to TYPE).


---
### DEFUN `%225-SCAN-FFT-EXCHANGE`
- **Args**: `(OP ARGS)`

  > Endeavour 225 step 4 (Pass 1): when (OP . ARGS) -- fft!, ifft! or %225-fft-planar! -- transforms a  >    16-bit tile, scan the exchange buffer's LET (%225-fft-exchange-let) so Pass 1 registers it as an  >    implicit scratch parameter, exactly where analysis will bind it.


---
### DEFUN `%225-FFT-EXPANSION`
- **Args**: `(TILE N W TYPE INVERSE SCALE RE-ACC IM-ACC &KEY XCH STORE-TYPE)`

  > Endeavour 225: the Crisp code of an in-place DIT FFT of TILE's N points by a workgroup of W threads  >    (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor symbols of  >    the real and imaginary parts, (real~ tile i) / (imag~ tile i) -- or functions of i returning the  >    place (the planar form's (~ re-tile i)).  Natural-order output.  >      sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per FUSED stage (radix 2^r, starting at  >      radix-2 stage s, half = 2^s): each thread takes groups b = 0 .. N/2^r - 1, W at a time; group b is  >      the 2^r elements  base + m half  (m = 0 .. 2^r - 1), base = 2^r half (b >> s) + (b mod half),  >      loaded into registers; then for t = 0 .. r-1 the radix-2 stage s+t pairs m with m + 2^t (bit t of  >      m clear) with twiddle W_N^k, k = (pos + (m mod 2^t) half) * N / 2^(s+t+1); then written back -> sync.  >    The groups of one fused stage are disjoint, so a thread reads and writes its own group with no  >    barrier in between.  SCALE multiplies the last fused stage's results (omitted when 1).  The  >    twiddles go to %225-const-table-ref as RAW doubles with the type keyword (the table's analyzer  >    makes them literals of TYPE).  *225-fft-max-radix* picks the fusion (%225-fft-stage-plan).  >    Step 4 (C9): with XCH -- a float scratch vector of 2N, re at i and im at N + i -- the tile holds  >    STORE-TYPE (half / bfloat16) and TYPE is float.  The bit reversal is then an out-of-place permute  >    into XCH (converting up), every stage works in XCH, and the LAST stage writes the tile through  >    (to-<store-type> ...): the only rounding to 16 bits is that final store.  >    Endeavour 226 step 4: the working layout is SWIZZLED (%226-fft-swizzle-p): element i lives at  >    i XOR ((i >> 4) & m), m = min(15, N/16 - 1), which takes the fused stages' shared-memory accesses from up  >    to 16-way bank conflicts to the 2 wavefronts a 64-bit access needs (measured on the H100: 122.6 -> ~55 us  >    at N = 1024).  The in-place bit-reversal swap becomes a register-held permute: each thread loads its N/W  >    elements (natural order, conflict-free), a barrier, then writes each to swz(reverse(e)).  Without XCH a  >    register-held un-swizzle closes the transform (load swz(e), barrier, write e), so the tile the user sees  >    is in natural order as before.  With XCH the last stage already writes the tile in natural order.  >    Endeavour 226 step 4b: with %226-fft-twiddle-base-p the twiddles come from ONE interleaved table (cos k,  >    sin k at 2k, 2k + 1: a single 64-bit read) and each radix-2 layer t of a fused stage reads only W_N^(pos  >    stride); its other butterflies multiply that by the exact constant W_(2^(t+1))^j (j = m mod 2^t, a swap  >    at the quarter turns).  A radix-8 stage reads 3 twiddles instead of 7 (measured on the H100: the twiddle  >    reads were ~11 of fft!'s 57 us at N = 1024).


---
### DEFUN `ANALYZE-225-FFT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 225 (step 3): (fft! tile &key (norm :backward) (batch 1)) and (ifft! tile ...).  Checks  >    the tile and the workgroup (each refusal says what to write -- design doc, FFT chapter, "Limits  >    and refusals"), then analyzes the generated in-place radix-2 transform (%225-fft-expansion).  >    Every thread of the workgroup must reach it: the expansion's barriers enforce that through the  >    existing barrier rule.  >    Step 4: a (complex half) / (complex bfloat16) tile computes in fp32 through a compiler-owned  >    exchange buffer (%225-fft-with-exchange; Pass 1 registers it, %225-scan-fft).


---
### DEFUN `ANALYZE-225-FFT-PLANAR`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 225 (step 3, A|D): (%225-fft-planar! RE IM &key inverse (norm :backward)) -- the transform of  >    the complex tile held as two scratch VECTORS, RE (real parts) and IM (imaginary parts), in place.  >    Internal: --differentiate's per-member split of a complex scratch tile (%223-rewrite-scratch-soa)  >    writes it in place of (fft! tile), and its VJP (registered below) is itself one of these on the  >    adjoint vectors.  Same expansion as fft!, through (~ RE i) / (~ IM i).  >    Step 4: half / bfloat16 vectors go through the fp32 exchange buffer (%225-fft-with-exchange).


---
### DEFPARAMETER `*226-FFT-SWIZZLE*`

  > Endeavour 226 step 4: where fft! / ifft! work in a swizzled shared-memory layout (%226-fft-swizzle-p,  >    %225-fft-expansion): :ptx (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.  >    Measured at N = 64 .. 4096: on the H100 it removes the bank conflicts that were most of fft!'s time; on  >    the BMG fft! was already at the memory floor and the swizzle's extra passes cost 5-60%.


---
### DEFPARAMETER `*226-FFT-SWIZZLE-MAX-HELD*`

  > Endeavour 226 step 4: the most elements per thread (N/W) the swizzled layout's register-held permutes  >    may keep; above it fft! keeps 225's in-place swap pass and natural layout.


---
### DEFPARAMETER `*226-FFT-TWIDDLE-BASE*`

  > Endeavour 226 step 4b: where fft! / ifft! read one twiddle per radix-2 layer from an interleaved (cos, sin)  >    table and make the layer's others with exact constants (%226-fft-twiddle-base-p, %225-fft-expansion): :ptx  >    (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.


---
### DEFUN `%226-FFT-SWIZZLE-P`
- **Args**: `(N W)`

  > Endeavour 226 step 4: T if the fft! of N points by W threads uses the swizzled working layout: the switch  >    is on for this target (*226-fft-swizzle*), N >= 32 (below it there is no bit above 4 to XOR in), and each thread holds at most  >    *226-fft-swizzle-max-held* elements in the register-held permutes.


---
### DEFUN `%226-FFT-TWIDDLE-BASE-P`

  > Endeavour 226 step 4b: T if this fft! expansion reads its twiddles one per layer from the interleaved table  >    (*226-fft-twiddle-base* is on for this target).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\analysis\structs.lisp`

### DEFUN `GET-ARRAY-ELEMENT-TYPE`
- **Args**: `(TYPE)`

  > Determines the element type of an array, pointer, cell, or tensor type.  >    Returns NIL if unknown.  >    Handles single-element list wrapping, e.g. ((array float 4)) → (array float 4).


---
### DEFUN `GET-STRUCT-MEMBER-INDEX`
- **Args**: `(STRUCT-TYPE-NAME MEMBER-NAME)`

  > Helper to find the physical index of a struct member, accounting for padding.  >    ADV-018: a def-type alias of a c-t-qualified struct, (def-type fast-cfg (my-cfg :exec :fast)),  >    is resolved to the qualified type first, so set! through an accessor works on it.


---
### DEFUN `NUMERIC-TYPE-CATEGORY`
- **Args**: `(TYPE-NAME)`

  > Returns the category (:signed-int, :unsigned-int, :float) if TYPE-NAME is a numeric  >    scalar in *crisp-types*, or NIL otherwise. Resolves aliases and derived types first.


---
### DEFUN `ANALYZE-STRUCT-CONSTRUCTION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (%construct-struct type-name arg1 arg2 ...) form.  >    Supports implicit promotion of base-type values to branded member types  >    in struct constructors (the birthplace of branded values).  >    Uses get-single-value-type to normalize function-call return type lists  >    (e.g. ((STORAGE GLOBAL)) -> (STORAGE GLOBAL)) before type comparison.


---
### DEFUN `ANALYZE-EXTRACT-STRUCT-MEMBER-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `%extract-struct-member` expression.  >    Form: (%extract-struct-member object-node index-literal)


---
### DEFUN `ANALYZE-INSERT-STRUCT-MEMBER-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a `%insert-struct-member` expression.  >    Form: (%insert-struct-member object-node index-literal value-node)


---
### DEFUN `%TENSOR-TYPE-P`
- **Args**: `(TYPE)`

  > Returns T if TYPE denotes a tensor (list or mangled-symbol form).


---
### DEFUN `%GET-TENSOR-ARITY`
- **Args**: `(TYPE)`

  > Returns the compile-time arity N of TYPE as an integer, or NIL.  >    Handles list form (tensor elem N ...), mangled-symbol form, and — BUG 039 — a `def-type`  >    ALIAS, resolved through canonicalize-type-specifier.


---
### DEFUN `%BUILD-TENSOR-FLAT-INDEX-FORM`
- **Args**: `(TARGET-SYM INDEX-FORMS)`

  > Builds a Crisp expression computing the flat element index for a tensor access.  >    flat = Σ_k( (~ (offset~ target) k) + index_k * (~ (strides~ target) k) )  >    for k in 0..(N-1).  Returns a Crisp form ready for analyze-expression.  >    All arithmetic is ulong: each index is wrapped in (to-ulong ...) to ensure  >    consistent types when the caller passes bare integer literals (int by default).


---
### DEFUN `%GET-TENSOR-ALIGN`
- **Args**: `(TYPE)`

  > Extracts the :align keyword from a tensor type specifier.  >    New 6-tuple (tensor elem N addr aln ct): align at position 4 = (fifth type).  >    Handles list form, mangled symbol, and — BUG 039 — a `def-type` ALIAS.  >   >    This matters as much as the arity: with the arity fixed but the align still unresolved the  >    analyzer would take the :strided fallback for a :compact tensor, which reads strides~ that a  >    compact type is not obliged to carry.


---
### DEFUN `%BUILD-TENSOR-COMPACT-FLAT-INDEX-FORM`
- **Args**: `(TARGET-SYM INDEX-FORMS)`

  > Builds the :compact flat-index form — Horner on extents only, NO offset reads.  >    :compact guarantees all offsets are zero at the kernel boundary, so we skip them.  >    N=1: flat = i_0  >    N>=2: flat = Horner(i_0..i_{N-1}, ext_1..ext_{N-1})


---
### DEFUN `%BUILD-TENSOR-COMPACT-OFFSET-FLAT-INDEX-FORM`
- **Args**: `(TARGET-SYM INDEX-FORMS)`

  > Builds the :compact-offset flat-index form — Horner on extents plus offset sum.  >    Strides are ignored (compact layout), but per-dimension offsets are read.  >    N=1: flat = offset[0] + i_0  >    N>=2: flat = Horner(i_0..i_{N-1}, ext_1..ext_{N-1}) + sum(offset[k])


---
### DEFUN `ANALYZE-AREF-EXPRESSION-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (~ target [index...]) or (~ref~ ...) expressions.  >    Tensor path dispatches on resolved :align:  >      :compact        → %build-tensor-compact-flat-index-form  (no offset, no stride)  >      :compact-offset → %build-tensor-compact-offset-flat-index-form (offset, no stride)  >      :strided / NIL  → %build-tensor-flat-index-form (offset + stride, safe fallback)  >   >    BUG 039: the cell / single-index fall-through now REJECTS multiple indices instead of  >    silently discarding all but the first.  >    Endeavour 206: (~ w i) on a microfloat block is the raw code at element i.  >   >    Endeavour 217: analyze-aref-expression (below) records a swizzled tile's S on the node.


---
### DEFUN `ANALYZE-AREF-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 217 wrapper: an element access of a swizzled tile records S on its array node, for  >    %aref-tensor-ir.


---
### DEFUN `%ANALYZE-SET!-SIMPLE-VARIABLE`
- **Args**: `(TARGET-FORM VALUE-NODE ENV LOCATION)`

  > Helper to analyze simple variable assignment (set! target-form value-node).  >    Endeavor 120 (gap #5): taints the variable :divergent when mutated inside a  >    divergent block, or when assigned a divergent value.  >    Endeavour 194: two levels.  Set inside a scope only some WARPS reach, or to a warp-uniform value, a  >    :uniform variable becomes :warp-uniform -- the other warps never saw the store.  The variable is also  >    recorded for the enclosing loop, whose early exits lower it once more (%194-judge-loop).


---
### DEFUN `%ANALYZE-SET!-STRUCT-ACCESSOR`
- **Args**: `(OP ARG-NODES VALUE-NODE ENV CONTEXT LOCATION TARGET-FORM)`

  > Helper to handle struct accessor logic for set!


---
### DEFUN `%CHECK-ELEMENT-STORE-TYPE`
- **Args**: `(TARGET-NODE VALUE-NODE LOCATION)`

  > Endeavour 186 (BUG 059): a set! into a storage ELEMENT must store the element's own type, the rule  >    a plain variable's set! already enforces (types-compatible-p: same type, a derived type of it, an  >    enum's keyword, ...).  Before 186 an element store was not checked at all and codegen wrote the  >    value at ITS width -- a float into a half element wrote 4 bytes into a 2-byte slot, a double into a  >    float overran the next element, an int and a float swapped bit patterns -- all silently.  Crisp asks  >    for an explicit conversion wherever data can be lost or reinterpreted, so this refuses and names it.  >   >    The value is taken in single-value context (get-single-value-type): (floor x) is (int float) and  >    stores its primary int.  A BRANDED value is compared by its base type.  A value whose type does not  >    resolve (a brand whose base is still a template parameter, or a brand renamed by --differentiate)  >    has no concrete type to compare and is let through.  Stores in an AD-generated _GRAD function are  >    not checked (see the scope note in the body).


---
### DEFUN `%ANALYZE-SET!-CALL-ACCESSOR`
- **Args**: `(TARGET-FORM VALUE-NODE ENV CONTEXT LOCATION)`

  > Helper to analyze set! when target is a function call or struct accessor.  >    Endeavour 224 (BUG 193): sub-case 2b' -- a soa-vector member write (m~ sv i) for any member  >    name, not only those that happen to be vector-component accessors (x~ y~ z~ w~ ...).


---
### DEFUN `ANALYZE-SET!-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (set! target value) expression.  >    Enforces struct and array immutability at kernel boundary.


---
### DEFUN `ANALYZE-INCOMPLETE-TYPE-ACCESSOR`
- **Args**: `(OP EXPR ENV CONTEXT LOCATION)`

  > Attempts to resolve a call like (color~ obj) where obj is (shirt :color :blue).  >    Returns a semantic-node (literal) if resolved, or NIL if not applicable.  >   >    Fix: float values now return value-type 'float instead of 'quote.  >    Endeavour 222: (m~ sv [i]) on a soa-vector is a member access (%222-soa-member-access).  >    Endeavour 225 (BUG 206): first, a template struct's constructor before any instance of it  >    (%225-uninstantiated-template-constructor-p) is analyzed as a template function call.


---
### DEFUN `ANALYZE-SCRATCH-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (make-scratch-cell ...) expression.  >  This marks the current function as an originator in BOTH analysis modes.


---
### DEFUN `ANALYZE-GLOBAL-SCRATCH-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (%make-global-scratch-cell <type>) expression.  >  This marks the current function as an originator in BOTH analysis modes.


---
### DEFUN `ANALYZE-%MAKE-CT-ARRAY`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (%make-ct-array elem-type val0 val1 ... valN-1).  >    elem-type is taken as a literal type symbol (not evaluated).  >    Returns a semantic-ct-array node of type (array elem-type N).  >    Used internally by marshall-tensor to assemble offset/strides/extents fields.


---
### DEFUN `%FOLD-SCRATCH-SIZE-EXPR`
- **Args**: `(X)`

  > Endeavour 212: X, a make-scratch-* size expression, with every foldable part folded to an integer --  >    integer literals, (+ - * / ...) of foldable parts, and (warp-size), which is %173-warp-size for the target  >    being compiled (32 on PTX, the profile's :simd-width on SPIR-V).  A per-dimension list (8 (warp-size)) is  >    folded element by element.  Anything else -- a keyword such as :match-workgroup-size, a runtime name, a  >    division by zero -- is returned as it was, so the hoisters see exactly what they saw before.  >    Why: the size reaches the metacrisp verbatim and the hoisters can only size a buffer from a number; per-warp  >    shared state needs (warps per workgroup) x K words, which differs between NVIDIA and BMG.


---
### DEFUN `%EXTRACT-SCRATCH-SIZE-EXPR`
- **Args**: `(OP ARGS)`

  > Extracts the user-supplied size expression from make-scratch-* args.  >    Endeavour 212: folded to an integer where it can be (%fold-scratch-size-expr), so (warp-size) may size a  >    per-warp buffer.  Every caller -- the Pass 1 scan, the analyzer and the AD rebuild of a scratch form --  >    records or re-emits this value.


---
### DEFUN `%175-SCRATCH-ADDRESS-SPACE`
- **Args**: `(ARGS)`

  > The :address-space requested in a make-scratch-* arg list, defaulting to :local.  >    Refuses anything but :local or :global -- a scratch buffer in :constant or a private space is  >    not a thing the hoisters can allocate, and silently downgrading is what BUG 083 was.


---
### DEFUN `%SCRATCH-TENSOR-CANONICAL-SPEC-BASE`
- **Args**: `(OP ARGS)`

  > Resolves type arguments of a make-scratch-{vector,matrix,tensor} form  >    to a canonical (tensor elem N addr align ct) spec.


---
### DEFUN `%SCRATCH-TENSOR-CANONICAL-SPEC`
- **Args**: `(OP ARGS)`

  > honours :address-space instead of hardcoding :local.  >   >    Implemented as a post-pass over the original's result rather than a reimplementation -- the  >    original resolves aliases, implicit ranks and storage-handle expansion, none of which this  >    changes.  It rewrites the address-space slot of the canonical  >    (tensor elem N addr align ct) tuple only when :global was asked for.


---
### DEFUN `%REGISTER-SCRATCH-TENSOR-IMPLICIT`
- **Args**: `(OP ARGS)`

  > Shared logic for scan-operator methods on make-scratch-{vector,matrix,tensor}.  >    Marks the current function as an originator and records the canonical-list type  >    in *implicit-arg-map* and the size-expr in *implicit-scratch-size-expr-map*.


---
### DEFUN `ANALYZE-SCRATCH-TENSOR-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes a (make-scratch-{vector,matrix,tensor} ...) expression.  >    Stores canonical-list type in *implicit-arg-map* and size-expr in  >    *implicit-scratch-size-expr-map*.  >    Endeavour 225 (BUG 206): a template-struct element type is instantiated first.  >    Endeavour 225: a rank-1 tile with a literal length is recorded for fft! (%225-record-scratch-tile).


---
### DEFUN `%MV-SOURCE-HEAD`
- **Args**: `(CANON)`

  > Return the head keyword (:cell or :tensor) from a canonical type, or NIL.


---
### DEFUN `%MV-SOURCE-ELEM`
- **Args**: `(CANON)`

  > Return the element-type symbol from a canonical storage handle type.


---
### DEFUN `%MV-SOURCE-ADDR`
- **Args**: `(CANON)`

  > Return the address-space keyword from a canonical storage handle type.


---
### DEFUN `%MV-SOURCE-ALIGN`
- **Args**: `(CANON)`

  > Return the :align keyword from a canonical storage handle type (tensors only).  >    New 6-tuple (tensor elem N addr aln ct): align at position 4 = (fifth canon).


---
### DEFUN `%MV-IS-STRUCT-ELEM`
- **Args**: `(ELEM-TYPE)`

  > Returns T if ELEM-TYPE is a registered def-struct type.


---
### DEFUN `%MV-PARSE-KWARGS`
- **Args**: `(KWARG-LIST)`

  > Parse a flat keyword-arg list like (:offset 2 :length 5 :major :row).  >    Returns a plist.


---
### DEFUN `%MV-EVAL-INTEGER`
- **Args**: `(FORM)`

  > Evaluate a compile-time integer form (bare integer or quoted integer).  >    Returns an integer or NIL.


---
### DEFUN `%MV-EVAL-LIST`
- **Args**: `(FORM)`

  > Evaluate a compile-time list form like '(2 3 4) or (2 3 4) for extents/strides.  >    Returns a list of integers or NIL.


---
### DEFUN `%MV-CHECK-RESTRICTIONS`
- **Args**: `(OP SRC-CANON NEW-ELEM LOCATION)`

  > Enforce compile-time restrictions for view constructors.  >    Signals a compiler-error on violation.


---
### DEFUN `%MV-RESULT-ALIGN`
- **Args**: `(SRC-ALIGN EXPLICIT-STRIDES-P COL-MAJOR-P)`

  > Determine result alignment given source alignment and constructor options.


---
### DEFUN `%MV-RESULT-CELL-TYPE`
- **Args**: `(NEW-ELEM ADDR)`

  > Build canonical cell result type: (cell elem addr).


---
### DEFUN `%MV-RESULT-TENSOR-TYPE`
- **Args**: `(NEW-ELEM RANK ADDR ALIGN &OPTIONAL (CT LAST))`

  > Build canonical tensor result type: (tensor elem rank addr align ct).


---
### DEFUN `%MV-ROW-MAJOR-STRIDES`
- **Args**: `(EXTENTS)`

  > Compute row-major strides for given extents list.  >    Innermost stride = 1; stride[k] = product(extents[k+1..N-1]).


---
### DEFUN `%MV-COL-MAJOR-STRIDES`
- **Args**: `(EXTENTS)`

  > Compute col-major strides for a 2D matrix with extents [height width].  >    stride_row=1, stride_col=height.


---
### DEFUN `ANALYZE-RING-GET-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 138 (Chapter 2): (ring-get RING INDEX) -> slot INDEX of RING.  >   >    A ring is ONE rank-(1+N) scratch tensor whose dim 0 IS the ring slot (see the  >    make-scratch-*-ring macros), so slot i is simply the ring VIEWED as a rank-N handle bumped by  >    i * slot-elems.  That means ring-get is a make-view with a RUNTIME offset — no new codegen,  >    and it reuses the view machinery wholesale.  >   >    INDEX may be runtime (the pipelining main loop uses (mod (+ idx 1) stages)); it rides  >    semantic-make-view's OFFSET-NODE.  The ring's compile-time dims come from the scan-time  >    scratch table keyed (fn . binding) — the same table Endeavor 137 added for TMA box-dims.


---
### DEFUN `%ANALYZE-TILE-RING-GET`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > The storage-handle (tile) ring case of ring-get — slot i as an offset view.


---
### DEFUN `ANALYZE-MAKE-VIEW-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes make-cell / make-vector / make-matrix / make-tensor.


---
### DEFUN `REGISTER-STRUCT-ANALYZERS`

  > Registers all struct/storage-handle expression analyzers.  >    Extends the original to add make-cell/vector/matrix/tensor view constructors.


---
### DEFUN `%083-REQUIRE-2D-TENSOR`
- **Args**: `(RAW-TYPE LOCATION)`

  > Validates that RAW-TYPE is a 2D tensor and returns the canonical 6-tuple list.  >    Unwraps single-element list wrappers and mangled symbols.  >    Signals crisp-compiler-error if the type is not a 2D tensor.


---
### DEFUN `%GET-TENSOR-CT`
- **Args**: `(CANON)`

  > Extracts the :contiguous-term keyword (6th element, index 5) from a  >    canonical tensor type 6-tuple, defaulting to :last when absent.


---
### DEFUN `ANALYZE-TRANSPOSE-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (transpose M) for 2D tensors.  >    Result type: (tensor elem 2 addr :strided src-ct).


---
### DEFUN `ANALYZE-COL-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (col index M) for 2D tensors.  >    Result type: (tensor elem 1 addr :strided :last).


---
### DEFUN `ANALYZE-ROW-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (row index M) for 2D tensors.  >    Result type: (tensor elem 1 addr :strided :last).


---
### DEFUN `ANALYZE-TRANSPOSE-BANG-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Analyzes (transpose! M). Expands to (set! M (transpose M)).  >    Signals a type error if M's type is :compact (result is :strided, incompatible).


---
### DEFUN `ANALYZE-%SOA-LAYOUT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 222: analyzes the internal (%soa-layout S pitch [member]) -- the byte start of  >    MEMBER's array in a soa block of struct S with field arrays of PITCH elements, or with no  >    member the block's footprint.  Expands to plain ulong arithmetic (%soa-layout-form) and  >    analyzes that.  Written by the system templates (footprint~), not by users.


---
### DEFUN `%222-SOA-MEMBER-ACCESS`
- **Args**: `(OP MEMBER-NAME EXPR OBJ-TYPE ENV CONTEXT LOCATION)`

  > Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element  >    struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and  >    (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not  >    a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors).  >    The view's tensor type is instantiated through the compiler first, so its accessors are  >    compiled into the module even when the type appears nowhere else.  >    Endeavour 224: a rank-1 vector / tensor of structs (AoS) too -- (m~ v) is the member's :strided  >    field view (%224-aos-member-view-form) and (m~ v i) is (~ (m~ v) i).  The view is told V's  >    layout (%224-aos-align), so a :compact V's view has literal offset and stride.


---
### DEFUN `%SOA-OPERAND-PARTS`
- **Args**: `(FORM ENV CONTEXT LOCATION WHO)`

  > Endeavour 222: analyzes FORM and returns its soa-vector parts (S addr align), or signals a  >    crisp-compiler-error naming WHO when FORM is not a soa-vector.


---
### DEFUN `%SOA-ACCESSOR-SYMBOL`
- **Args**: `(MEMBER-NAME)`

  > Endeavour 222: the NAME~ accessor symbol for MEMBER-NAME, in MEMBER-NAME's package (where  >    the struct's own accessors live).


---
### DEFUN `ANALYZE-GET-STRUCT-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 222: (get-struct sv i) -- element I of the soa-vector SV as a new struct value,  >    gathered member by member: (%construct-struct S (m1~ sv i) ...).  SV must be free of side  >    effects (it is evaluated once per member).


---
### DEFUN `ANALYZE-%SOA-OVER-SCRATCH-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 222: (%soa-over-scratch S addr n scratch-form) -- the compact soa-vector of N  >    elements of S over SCRATCH-FORM's storage.  Written by make-scratch-soa-vector only.  >    The soa-vector type is instantiated through the compiler first (step 4's lesson: an eval'd  >    template leaves its accessors uncompiled).  >    Endeavour 225: the tile is recorded for fft! (%225-record-scratch-tile), after its inner  >    make-scratch-vector of ulong words recorded itself under the same binding.


---
### DEFUN `%224-SOA-MEMBER-SET-TARGET`
- **Args**: `(OP ARG-NODES TARGET-FORM ENV CONTEXT LOCATION)`

  > Endeavour 224 (BUG 193): when TARGET-FORM is (m~ sv i) -- ARG-NODES its two analyzed  >    arguments -- and SV is a soa-vector whose element struct has a member M, analyzes the target in  >    :write mode through %222-soa-member-access and returns that node (an aref of the member's  >    field view).  Returns NIL for anything else, so set! carries on as before.


---
### DEFUN `%225-UNINSTANTIATED-TEMPLATE-CONSTRUCTOR-P`
- **Args**: `(OP)`

  > Endeavour 225 (BUG 206): T when OP is MAKE-X%DISPATCH -- the constructor alias of struct template  >    X, which (make-x ...) expands to -- and no overload of it exists yet (no instance of X has been  >    made in this compilation), while X itself is a registered template.  Such a call is a template  >    instantiation waiting for its argument types, not an unknown form.  >    NIL when MAKE-X%DISPATCH is a MACRO: an INCOMPLETE template (a :c-t field with no default, 037/07's  >    fake-cell) installs it as one at partial instantiation, and analyze-expression macroexpands it  >    (the corpus caught the first version sending 037/07 to analyze-function-call).


---
### DEFUN `%225-RECORD-SCRATCH-TILE`
- **Args**: `(CONTEXT N ELEM LAYOUT AS)`

  > Endeavour 225: records the scratch tile being bound (the context's current binding name) in  >    *225-scratch-tiles*: N elements of ELEM, LAYOUT :aos or :soa, address space AS.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\anf-transform.lisp`

### DEFVAR `*ANF-COUNTER*`

---
### DEFUN `ANF-FRESH-TEMP`

---
### DEFUN `ANF-IS-ATOMIC?`
- **Args**: `(EXPR)`

  > Returns true if EXPR is considered an atomic value in ANF.  178: strings included.


---
### DEFUN `ANF-NORMALIZE-ARGS`
- **Args**: `(ARGS)`

  > Returns (VALUES normalized-args bindings-list)


---
### DEFUN `ANF-NORMALIZE-PLACE`
- **Args**: `(PLACE)`

  > Returns (VALUES normalized-place bindings)  >    Normalizes a place for mutation (e.g. the left side of a set!).  >    An atomic place stays unchanged, while accessors have their parent argument hoisted.


---
### DEFUN `%ANF-NORMALIZE-SET!`
- **Args**: `(EXPR IS-NESTED?)`

---
### DEFUN `%ANF-NORMALIZE-IF`
- **Args**: `(OP EXPR IS-NESTED?)`

---
### DEFUN `%ANF-NORMALIZE-IF+`
- **Args**: `(OP EXPR IS-NESTED?)`

---
### DEFUN `%ANF-NORMALIZE-COND`
- **Args**: `(EXPR IS-NESTED?)`

---
### DEFUN `%ANF-NORMALIZE-LET`
- **Args**: `(EXPR IS-NESTED?)`

---
### DEFPARAMETER `*DOTIMES-FAMILY-NAMES*`

  > Endeavour 172: the head names of the counted-loop family.  Every member has the shape  >    (HEAD (VAR OPERAND...) BODY...): VAR is bound in BODY, the operands are evaluated once  >    before the loop.  ANF and the AD walker treat all of them exactly like dotimes.


---
### DEFUN `%DOTIMES-FAMILY-HEAD-P`
- **Args**: `(HEAD)`

  > True when HEAD names a counted-loop family member (dotimes, dec-times, ... and their  >    + variants), compared by symbol name so the reading package does not matter.


---
### DEFUN `%DOTIMES-BACKWARD-HEAD`
- **Args**: `(HEAD)`

  > The head the AD backward walk emits for a forward counted loop HEAD: the plain (non +)  >    form, since the backward kernel re-checks nothing about uniformity.  DOTIMES and DOTIMES+  >    map to the dotimes symbol exactly as before endeavour 172.


---
### DEFUN `%ANF-NORMALIZE-DOTIMES`
- **Args**: `(OP EXPR IS-NESTED?)`

  > ANF-normalizes a counted-loop family form (OP (VAR OPERAND...) BODY...).  Each operand is  >    normalized to an atom (its bindings hoisted ahead of the loop, in order); the body is  >    transformed in place, never hoisted.  When IS-NESTED? the loop is bound to a fresh temp.


---
### DEFUN `%ANF-NORMALIZE-WHILE`
- **Args**: `(OP EXPR IS-NESTED?)`

---
### DEFUN `%ANF-NORMALIZE-ATOMIC`
- **Args**: `(OP EXPR IS-NESTED?)`

---
### DEFPARAMETER `*ANF-UNEXPANDED-MACROS*`

  > Operators anf-normalize handles ITSELF.  When one of them is also a macro, it must not be  >    macroexpanded before the dispatch below sees it.


---
### DEFPARAMETER `*ANF-OPAQUE-STATEMENT-NAMES*`

  > Forms anf-normalize passes through WHOLE (bound to a temp when nested): their coordinate / dimension  >    tuples are not expressions to flatten, and the backward walk meets them as single statements.


---
### DEFPARAMETER `*ANF-ATOMIC-OP-NAMES*`

  > The place-taking atomic operators, normalized by %anf-normalize-atomic.


---
### DEFUN `%ANF-BIND-IF-NESTED`
- **Args**: `(FORM BINDINGS IS-NESTED?)`

  > The tail every anf-normalize clause shares: return FORM with its BINDINGS -- or, when IS-NESTED?, bind  >    it to a fresh temp (appended after BINDINGS) and return the temp.  Callers normalize FORM's  >    sub-forms BEFORE calling this, so the temp is minted after theirs, as it always was.


---
### DEFUN `ANF-NORMALIZE`
- **Args**: `(EXPR IS-NESTED?)`

  > Returns (VALUES normalized-expr bindings-list).  >    Phase 1c: added opaque pass-through for load-tile-at / store-tile-at  >    and their internal *-bwd / bare load-tile / store-tile variants.


---
### DEFUN `%STRIP-CTX-DECLARES`
- **Args**: `(EXPR)`

  > Recursively strip (declare (grid-level)), (declare (workgroup-level)) and (endeavour 219) (declare (type ..))  > from let/progn bodies before ANF transform.


---
### DEFUN `%ANF-TRANSFORM`
- **Args**: `(EXPR)`

  > Internal helper for recursive ANF transformation.  > Pre-strips execution-context declares so anf-normalize never sees them.


---
### DEFVAR `*AD-SHADOW-RENAME-COUNTER*`

  > Counter for the NAME%SHn symbols minted by %alpha-rename-shadowed-lets (ADV-001).


---
### DEFUN `%FRESH-SHADOW-NAME`
- **Args**: `(SYM)`

  > A fresh symbol NAME%SHn in SYM's package, for a renamed shadowing binding.


---
### DEFUN `%RENAMABLE-VAR-P`
- **Args**: `(SYM)`

  > T for a symbol that names a lexical variable: not a keyword, not NIL / T.


---
### DEFUN `%ALPHA-RENAME-SHADOWED-LETS`
- **Args**: `(FORM &OPTIONAL ENV BOUND)`

  > Returns FORM with shadowing let / counted-loop bindings alpha-renamed (ADV-001).  >    ENV is an alist old-symbol -> new-symbol for renamings in scope; BOUND lists the names bound  >    by enclosing lets / loops of this form.  Operator positions are never renamed.


---
### DEFPARAMETER `+NARY-FOLD-OPS+`

  > BUG 127: operators whose call form with more than two operands folds LEFT (src/analysis/ops.lisp).


---
### DEFPARAMETER `+NARY-CHAIN-OPS+`

  > BUG 127: comparisons whose call form with more than two operands CHAINS (src/analysis/ops.lisp).


---
### DEFUN `%NARY-NORMALIZE`
- **Args**: `(FORM)`

  > BUG 127: FORM with every operator call of more than two operands rewritten to two-operand forms --  >    (* a b c) -> (* (* a b) c), (< a b c) -> (and (< a b) (< b c)) -- by the SAME helpers the analyzer  >    uses (%nary-fold-left, %nary-chain-comparison).  AD reads SOURCE through anf-transform, not the  >    analyzer's nodes, so without this the backward pass still differentiated (* a b c) as (* a b)  >    (found by 190-compile-api/04-nary-product-ad: analytical 3, numerical 12).  declare and quote forms  >    are left alone.


---
### DEFUN `ANF-TRANSFORM`
- **Args**: `(EXPR)`

  > Transforms a Crisp expression into A-Normal Form.  >    BUG 127: first rewrites n-ary operator calls into two-operand forms (%nary-normalize), exactly as  >    the analyzer reads them.  >    ADV-001: then alpha-renames let bindings that shadow a name in scope, because ANF flattens  >    nested lets and the AD walk keys adjoints by name (see %alpha-rename-shadowed-lets).


---
### DEFUN `ANF-TRANSFORM-MODULE`
- **Args**: `(FORMS)`

  > Iterates over top-level forms, running ANF transform on function/kernel bodies.


---
### DEFUN `FLATTEN-ANF-BODY`
- **Args**: `(ANF-BODY)`

  > Flattens an ANF body into a sequential list of bindings and side-effects.  > Returns a list of elements formatted as either (var expr), (var0 var1 expr) for  > multi-value bindings, or just expr (for side-effects).  > Accepts bindings of length >= 2 (fix: was = 2, dropping multi-value bindings).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\api.lisp`

### DEFVAR `*API-TEMP-ROOT*`

  > Directory under which COMPILE-SOURCES makes one private temp directory per compile.  NIL means  >    <system temp>/crisp-api/.  Tests rebind it so 'no files left behind' is checkable.


---
### DEFVAR `*API-TEMP-COUNTER*`

  > Makes temp directory names unique within this image (a random part makes them unique across images).


---
### DEFVAR `*API-RANDOM-STATE*`

  > Seeded on first use, at RUN time: a saved image's default random state is identical in every  >    process started from it, so two compile servers would otherwise pick the same temp names.


---
### DEFPARAMETER `+API-REJECTED-FLAG-PREFIXES+`

  > Flags the compile API refuses, with the reason.  Matched as prefixes.


---
### DEFPARAMETER `+API-CHOICE-FLAGS+`

  > Valued flags with a fixed set of spellings: (PREFIX SETTING-KEY CHOICES).


---
### DEFPARAMETER `+API-FREE-VALUE-FLAGS+`

  > Valued flags whose value is checked later by the compiler itself: (PREFIX SETTING-KEY).


---
### DEFPARAMETER `+API-BOOLEAN-FLAGS+`

  > Flags that switch something on: (FLAG SETTING-KEY).


---
### DEFUN `%API-PARSE-FLAGS`
- **Args**: `(FLAGS)`

  > FLAGS (a list of strings, as crisp-compile takes them) as a settings plist.  >    Returns (values SETTINGS NIL) or (values NIL MESSAGE) -- MESSAGE names the offending flag.  >    Unknown flags are REJECTED (the CLI ignores them; an API caller deserves to hear about a typo).  >    --link-bitcode=PATH (repeatable) collects under :link-bitcode, in order; PATH must be absolute,  >    because the compiler runs in its own directory, not the caller's.


---
### DEFUN `%API-PARSE-TARGET`
- **Args**: `(TARGET)`

  > TARGET ("spv", "spirv" or "ptx", any case) as a backend keyword, or NIL if unknown.


---
### DEFUN `%API-FLAG-WARNINGS`
- **Args**: `(SETTINGS)`

  > The warnings crisp-compile prints for SETTINGS (parse-cli-args), as diagnostics.  >    One deliberate difference: the fast-vs-preserve warning needs an EXPLICIT --denormal-handling=preserve.  >    parse-cli-args warns whenever precision is fast, because :preserve is merely the default there.


---
### DEFUN `%API-DIAGNOSTIC`
- **Args**: `(SEVERITY MESSAGE &KEY FILE (LINE 0) (COLUMN 0))`

  > One diagnostic plist.  LINE / COLUMN are 1-based, 0 when unknown -- always 0 today: Crisp locates  >    errors by form path, not by line (TODO(190)).


---
### DEFUN `%API-CONDITION-MESSAGE`
- **Args**: `(C)`

  > C's report as one string, with its source location (a form path) when it has one -- the same text  >    print-compiler-error writes, without the 'Crisp compilation failed in' header.


---
### DEFUN `%API-STDERR-DIAGNOSTICS`
- **Args**: `(TEXT)`

  > Lines of TEXT (what the compile wrote to *error-output*) that start with WARNING: as :warning diagnostics.


---
### DEFUN `%API-MAKE-TEMP-DIR`

  > A fresh, empty, private directory for one compile.


---
### DEFUN `%API-WRITE-SOURCES`
- **Args**: `(SOURCES DIR)`

  > Writes each (TEXT . VIRTUAL-NAME) of SOURCES as DIR/<i>/<name> and returns  >    (values FILES NAME-BY-PATH) -- the files in order, and an alist from namestring to virtual name.  >    Each source gets its own subdirectory, so two sources may share a virtual name.


---
### DEFUN `%API-VIRTUAL-NAME`
- **Args**: `(PATHNAME NAMES)`

  > The virtual name of the temp file PATHNAME (see %api-write-sources), or NIL.


---
### DEFUN `%API-METADATA-PACKAGE`

  > A private package to read .metacrisp text into, so its symbols never land in a compiler package.  >    It imports CL:NIL and CL:T: a package that uses nothing would otherwise read `nil` (e.g.  >    `:size-expr nil`) as a symbol of its own -- true, not false.


---
### DEFUN `%API-READ-METACRISP`
- **Args**: `(PATH)`

  > Every top-level form of the .metacrisp at PATH, read safely (*read-eval* off, private package).


---
### DEFUN `%API-SECTION`
- **Args**: `(FORMS KEY)`

  > The body of the top-level (KEY ...) form in FORMS.


---
### DEFUN `%API-KW`
- **Args**: `(SYM)`

  > SYM (from the private package) as a keyword.


---
### DEFPARAMETER `+API-SCALAR-SIZES+`

  > Bytes of each scalar type a physical slot can carry.


---
### DEFUN `%API-SIZE-ALIGN`
- **Args**: `(TYPE ALIASES STRUCTS)`

  > (values BYTES ALIGNMENT) of TYPE laid out as C would: a scalar; (ARRAY T N); or a def-struct by  >    name, plain or parameterised -- (POINT EARNESTNESS 3.0) carries a compile-time field that takes  >    no space -- with each field at its natural alignment and the whole rounded to the largest.  NIL  >    when TYPE cannot be sized.  STRUCTS: alist of struct name -> ((FIELD TYPE) ...).


---
### DEFUN `%API-SLOT`
- **Args**: `(ENTRY &OPTIONAL ALIASES STRUCTS)`

  > One :physical-signature ENTRY, (INDEX TYPE), as a slot plist.  TYPE may be a def-type alias (a  >    record's FFF field is a float), so it is resolved through ALIASES first.  A by-value struct is an  >    :aggregate, sized by C layout rules (%api-size-align).  (Records and fixed arrays never reach here  >    whole: the metacrisp splits them, one entry per field / element -- BUG 133.)


---
### DEFUN `%API-RESOLVE-TYPE`
- **Args**: `(TYPE ALIASES)`

  > TYPE with def-type aliases followed (ALIASES: alist of symbol-name -> type form).


---
### DEFUN `%API-ROLES`
- **Args**: `(KIND RANK FIRST LAST)`

  > The (ROLE AXIS SLOT) entries of a parameter of KIND / RANK spanning physical slots FIRST..LAST.  >    The layout is the one the hoisters fill (src/hoist-l0/main.lisp, cell ~L1210, tensor ~L1387).


---
### DEFUN `%API-TENSOR-TYPE-RANK`
- **Args**: `(TYPE)`

  > The rank a tensor TYPE form spells out -- (tensor ELEM N ...), (vector ...) = 1, (matrix ...) = 2 --  >    or NIL when TYPE is not a tensor form.  Implicit (scratch) params carry no :rank key, only this.


---
### DEFUN `%API-TYPE-ALIGN`
- **Args**: `(TYPE)`

  > The :align a tensor TYPE form spells out: positional in (tensor ELEM N SPACE ALIGN ORDER), a  >    keyword argument in (vector ELEM :align A ...) / (matrix ...).  NIL if absent.


---
### DEFUN `%API-PARAM`
- **Args**: `(DECL ALIASES RECORD-NAMES &KEY IMPLICIT)`

  > One :declared-signature DECL (or, with IMPLICIT, one :implicit-params entry) as a parameter plist.  >    Item 2 (A9): implicit params share the list, told apart by :purpose.


---
### DEFUN `%API-KERNELS-OF-METACRISP`
- **Args**: `(PATH)`

  > The kernel plists described by the .metacrisp at PATH.


---
### DEFUN `%API-DECL-PLIST`
- **Args**: `(FORM)`

  > The keyword arguments of a declaration FORM such as (global-size :set-to 256), or NIL.


---
### DEFUN `%API-PARAM-REF`
- **Args**: `(SYM PARAMS)`

  > SYM (a name in a declaration) as (:param INDEX) into PARAMS, or (:unknown NAME).


---
### DEFUN `%API-GEOMETRY`
- **Args**: `(K PARAMS)`

  > Kernel K's launch geometry declarations, normalised -- the same reading the L0 hoister gives them  >    (src/hoist-l0/main.lisp %l0-emit-dispatch):  >      :local     (X Y)  from local-size :set-to (int or list); (1 1) otherwise.  local-size :derive-from  >                        is NOT honoured, as in the hoister.  >      :dispatch  :global-size, else :num-groups (which the hoister reads exactly like global-size), else NIL  >      :strategy  :one-thread-per | :exact | :strided | :interleaved | NIL  >      :set-to    list of integers and (:param I) references  >      :derive    (:tensor I) for a bare symbol, (:scalars I ...) for a list  >      :tile-shape list of integers;  :occupancy a number


---
### DEFUN `%API-MARK-POINTER-SLOTS`
- **Args**: `(SLOTS PARAMS)`

  > SLOTS with every parameter's :pointer-role slot reported as a pointer in that parameter's address  >    space, and every other cell / tensor layout slot (byte size, offsets, strides, extents, length) as  >    the ulong it always is.  The .metacrisp records the TARGET's view of a slot, which is not always  >    the layout: SPIR-V says (C-POINTER ADDRESS-SPACE GLOBAL) but PTX says ULONG for a pointer (a  >    .param .b64), and a PTX scratch cell is listed (ULONG VOIDP ULONG) although its slots are pointer,  >    byte size, offset (found on the H100, 2026-10-22).  The roles are the same on every target, so  >    they decide.


---
### DEFUN `%API-WRITE-KERNEL-METACRISP`
- **Args**: `(KERNEL PATH SOURCE OUTPUT-TARGETS)`

  > Writes a .metacrisp for the one KERNEL (a symbol) at PATH -- the same sequence  >    generate-metadata-for-file writes per kernel, minus its --differentiate redirection to K_GRAD.


---
### DEFUN `%API-DIFFERENTIATE-KERNELS`
- **Args**: `(FILEPATH OUTPUT CAPTURED-FORMS GRAD-META-PATHS)`

  > The kernels of a --differentiate compile, in order: each forward kernel, then its _grad.  >    crisp-compile's .metacrisp describes ONLY the _grad kernel (F4), though the module holds both,  >    so the primal's is written here, into the compile's private temp directory -- the CLI's files  >    are untouched (tests/run-specs.lisp tells a backward metacrisp by its text, so a primal added  >    to that file would trip %152-assert-no-schedule-leak).  >    GRAD-META-PATHS are generate-metadata-for-file's, one per forward kernel in the same order as  >    the names below (it derives them the same way).


---
### DEFUN `%API-PAIR-ADJOINTS`
- **Args**: `(KERNELS)`

  > KERNELS with :grad-of on every kernel and :adjoint-of on every parameter (NIL when not a gradient).  >    A kernel <K>_grad is the gradient of kernel K when both are present.  In it, parameter P is the  >    adjoint of Q when P is <Q>_grad, Q is a parameter of K, and P is NOT -- so a user's own parameter  >    named x_grad is never mistaken for an adjoint.  The AD pass names adjoints this way; deriving the  >    pairing here keeps the compiler untouched (decision for review: it could instead be emitted by  >    the AD pass into the metacrisp).


---
### DEFUN `%API-READ-OCTETS`
- **Args**: `(PATH)`

  > The bytes of the file at PATH.


---
### DEFUN `%API-COMPILE-IN-DIR`
- **Args**: `(FILES NAMES SETTINGS BACKEND)`

  > Compiles FILES (the temp copies of the sources) for BACKEND with SETTINGS.  Returns the result  >    plist.  Mirrors compile-files for ONE target, with metadata always on and every failure caught.


---
### DEFUN `COMPILE-SOURCES`
- **Args**: `(SOURCES &KEY (TARGET spv) FLAGS)`

  > The compile API's Lisp core (endeavour 190).  Compiles SOURCES -- a list of (TEXT . VIRTUAL-NAME),  >    compiled in order as if one file -- for TARGET ("spv" or "ptx") with FLAGS (strings, as  >    crisp-compile takes them).  Never quits, never writes to *standard-output*, leaves no files.  >    Returns a plist:  >      (:status :ok | :compile-error | :invalid-argument | :internal-error  >       :diagnostics ((:severity :error|:warning|:note :message STR :file STR :line N :column N) ...)  >       :modules ((:binary OCTETS  >                  :kernels ((:name STR  >                             :slots ((:type KW :size N :address-space KW-or-NIL) ...)      ; physical args  >                             :params ((:name STR :kind :scalar|:cell|:tensor|:record :direction :in|:out  >                                       :element-type KW :rank N :address-space KW-or-NIL  >                                       :roles ((ROLE AXIS SLOT) ...)) ...)) ...)))))  >    v1 always yields exactly one module on success.


---
### DEFPARAMETER `+API-PROTOCOL-VERSION+`

  > Bumped on any incompatible change to the server framing or record set.


---
### DEFUN `%PROTO-OCTETS`
- **Args**: `(PAYLOAD)`

  > PAYLOAD (a string, an integer, a keyword or an octet vector) as an octet vector.


---
### DEFUN `%PROTO-WRITE-RECORD`
- **Args**: `(STREAM TAG PAYLOAD)`

  > Writes one record (see the framing above) to the octet STREAM.  A NIL payload writes nothing.


---
### DEFUN `%PROTO-READ-RECORD`
- **Args**: `(STREAM)`

  > Reads one record from the octet STREAM: (values TAG PAYLOAD-OCTETS), or NIL at end of file.  >    Signals an error on a malformed record.


---
### DEFUN `%PROTO-READ-REQUEST`
- **Args**: `(STREAM)`

  > Reads one request from STREAM.  Returns (values TARGET FLAGS SOURCES), or NIL at end of file.  >    SOURCES is a list of (TEXT . VIRTUAL-NAME), as compile-sources takes it.


---
### DEFUN `%PROTO-WRITE-RESULT`
- **Args**: `(STREAM RESULT)`

  > Writes RESULT (a compile-sources plist) to STREAM as a RESPONSE (see the framing above).


---
### DEFUN `SERVE-REQUESTS`
- **Args**: `(IN OUT)`

  > The compile server loop: reads requests from the octet stream IN until end of file, answers each  >    on the octet stream OUT.  A malformed request is answered with internal-error and ends the loop  >    (the stream can no longer be trusted to be in sync); the client then starts a fresh server.


---
### DEFUN `SERVE-MAIN`

  > `crisp-compile --serve`: speaks the compile-server protocol on the process's stdin / stdout.  >    The protocol owns stdout, so every Lisp stream that might print is pointed at stderr first.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\autodiff.lisp`

### DEFUN `%VJP-VIA-TILE-BODY-MAP`
- **Args**: `(FORM)`

  > The (map-elements! ACC #'FN) call in a via-tile BODY, or NIL.  >   >    Returns (values ACC-SYM FN-FORM).  Looks only after the accum binding, which is the only  >    place a fused epilogue can legally be — it does not search the whole form.


---
### DEFUN `%189-SCALAR-ADJ-KIND`
- **Args**: `(TYPE-SPEC)`

  > BUG 189: :DOUBLE or :FLOAT when TYPE-SPEC is the scalar adjoint type double / float (any  >    package -- crisp.compiler shadows both names), else NIL (a struct, tensor, or unknown type,  >    which the boundary conversion leaves alone).


---
### DEFUN `%189-AGREED-KIND`
- **Args**: `(KINDS)`

  > BUG 189: the one scalar adjoint kind shared by every element of KINDS (one per companion  >    overload), or NIL when KINDS is empty, has a NIL, or disagrees.


---
### DEFUN `%189-COMPANION-BOUNDARY-KINDS`
- **Args**: `(BKWD-FN N-SEEDS N-DELTAS)`

  > BUG 189: the companion BKWD-FN's boundary types, read from its compiled signatures in  >    *function-table*.  Returns (values SEED-KINDS DELTA-KINDS): for seed i the kind  >    (%189-scalar-adj-kind) of its T_GRAD<i> parameter, for delta j that of its j-th return type  >    -- each :DOUBLE / :FLOAT when every overload of BKWD-FN agrees, else NIL (convert nothing).  >    An unregistered companion gives all NILs.


---
### DEFUN `%189-CALLER-ADJ-DOUBLE-P`
- **Args**: `(ARG)`

  > BUG 189: T when the CALLER's adjoint of ARG is DOUBLE.  The kernel walk zeroes a kernel INPUT's  >    adjoint at (or (%ad-promotes-to-double-p in-type) any-output-double) and every other adjoint at  >    the chain type (%gbw-assemble-backward), and the sub-function walk zeroes all of them at its  >    chain type.  So: the chain type (*ad-any-output-double*), or a kernel input param (from  >    *195-ad-param-types*, bound by generate-backward-walk) whose own adjoint promotes to double.


---
### DEFUN `%189-SEED-AT-COMPANION-KIND`
- **Args**: `(FORM KIND)`

  > BUG 189: the caller's seed FORM (an adjoint at the caller's chain type) as the companion's  >    T_GRAD of KIND: (to-double FORM) for :DOUBLE under a FLOAT chain (an integer / double return),  >    (to-float FORM) for :FLOAT under a DOUBLE chain, else FORM (incl. KIND NIL: unknown).


---
### DEFUN `%189-DELTA-AT-CALLER-TYPE`
- **Args**: `(DELTA KIND ARG)`

  > BUG 189: the returned DELTA (of KIND per the companion's signatures) as it is accumulated into  >    ARG's caller-side adjoint: (to-float DELTA) when KIND is :DOUBLE and that adjoint is FLOAT  >    (set! does not narrow a (+ float double)), else DELTA.


---
### DEFUN `%EMIT-SUB-FN-BACKWARD`
- **Args**: `(FN ARGS BKWD-FN T-ADJ-FORMS N-FP PKG EMIT-FN LOCAL-ADJ-FN
              &OPTIONAL (SYM-PREFIX BW))`

  > Emits the call to BKWD-FN and routes returned deltas / passed-through  >    &out grad-tensors per the AD convention.  >   >    - Scalar arg: one delta from multi-value return → accumulated into  >      (local-adj arg).  >    - Record/struct arg (looked up via *record-param-field-adjs*): N deltas  >      in declaration order → accumulated into each per-field synth adj.  >    - Endeavour 224: a struct arg with a shadow (*struct-kernel-param-shadows*): one delta per  >      float leaf, in declaration order → each field's adjoint.  >    - Tensor arg (identified via fn's :tensor-param-indices registry slot):  >      pairs with an &out arg in the call.  The kernel's corresponding  >      `<arg>_GRAD` is passed; the chain rule's atomic-add happens inside  >      the sub-fn body.  No scalar delta to accumulate.  >   >    BUG 189: the call boundary converts between the caller's adjoint chain and  >    the companion's types, read from BKWD-FN's signatures  >    (%189-companion-boundary-kinds): each seed is passed at its T_GRAD type  >    (%189-seed-at-companion-kind) and a DOUBLE delta is narrowed into a FLOAT  >    caller adjoint (%189-delta-at-caller-type).  A position the companion's  >    overloads disagree on converts nothing, as before.  >   >    The call is emitted whenever there's any accumulation OR any tensor  >    arg (the tensor case writes via &out, not via accumulation, but the  >    call itself still needs to happen).


---
### DEFVAR `*FFI-BASEPTR-SRC*`

  > Endeavor 123 (FFI-AD) backward-walk dynamic map: pointer-temp-sym -> source  >    storage sym, built from (temp (base-ptr~ src)) ANF bindings. Lets  >    %emit-foreign-backward route a foreign pointer argument's gradient SHADOW to  >    the source storage's grad cell, <src>_GRAD. Bound in generate-backward-walk.


---
### DEFUN `%EMIT-FOREIGN-BACKWARD`
- **Args**: `(FN ARGS T-ADJ-FORMS PKG EMIT-FN LOCAL-ADJ-FN)`

  > Endeavor 123 (FFI-AD): emits the user-supplied VJP call for foreign function  >    FN. Call shape mirrors the mechanically-derived VJP signature:  >   >        (BKWD  primals...  seeds...  shadows...)  >   >      - primals = ARGS (the original forward args, in order)  >      - seeds   = T-ADJ-FORMS (adjoints of the active returns; empty for => nil)  >      - shadows = (base-ptr~ <src>_GRAD) for each c-pointer/voidp param, where  >                  <src> is the storage the forward pointer came from via  >                  (base-ptr~ <src>), resolved through *ffi-baseptr-src*.  >   >    The VJP returns one delta per ACTIVE SCALAR input (float/int), in forward  >    order; each is accumulated into that input arg's local adjoint. Pointer-input  >    gradients are written through the shadow pointers by the VJP body, not  >    returned. Handles and other passive params get nothing.


---
### DEFUN `%CRISP-FLOAT-TENSOR-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC resolves to a tensor/vector/matrix whose element type  >    is a float type (float, double, etc.).  Non-float tensors (e.g. vector long)  >    are not differentiable and should not receive gradient parameters.


---
### DEFUN `%ENSURE-TENSOR-READ-WRITE`
- **Args**: `(TYPE-SPEC)`

  > For backwards compatibility: returns the canonical 6-tuple unchanged.  >    Access was removed; tensors are always read-write.


---
### DEFUN `%STRIP-ACCESSOR-TILDES`
- **Args**: `(ACCESSOR)`

  > Strips trailing tilde, and leading tilde if present, from an accessor  >    name string.  X~ → X, ~X~ → X.


---
### DEFVAR `*AD-BARRIER-RING-SYMS*`

  > Symbols bound by make-async-barrier / make-async-barrier-ring in the kernel being  >    differentiated.  Bound by generate-backward-walk.


---
### DEFUN `%AD-VIEW-CONSTRUCTOR-P`
- **Args**: `(FORM)`

  > T when FORM is a pure VIEW constructor over a base storage handle.  >   >    All of these take the BASE first and carry only address arithmetic afterwards — strides,  >    offsets, a ring slot index — which is what makes 138's rule apply uniformly to them:  >    THE ADJOINT OF A VIEW IS THE SAME VIEW OF THE ADJOINT.  A view owns no storage, so it has  >    no adjoint of its own to allocate; its gradient is its base's gradient, seen through the  >    same arithmetic.


---
### DEFUN `%AD-COLLECT-VIEW-ALIASES`
- **Args**: `(FLAT-ANF)`

  > Alist SYM -> VIEW-FORM for every symbol bound to a pure view constructor.  >   >    Two distinct populations, both needed:  >      - ANF TEMPS that ANF hoisted a view into, e.g. `(%ANF-T-3 (RING-GET TILES 0))`, so  >        accessors can see through the hoist (139/02).  >      - USER BINDINGS that reinterpret a parameter, e.g.  >        `(C (make-matrix C0 float 16 8 :strides '(16 1)))` (135/09), so the adjoint namer  >        resolves C to a view of C0's gradient rather than inventing an unbacked C_ADJ.


---
### DEFUN `%AD-COLLECT-BARRIER-RING-SYMS`
- **Args**: `(FLAT-ANF)`

  > The symbols in FLAT-ANF bound to a BARRIER (ring) constructor.  >   >    Needed because `ring-get` means two different things depending on what it indexes, and the  >    walk cannot tell them apart from the call alone.


---
### DEFUN `%AD-INERT-RING-GET-P`
- **Args**: `(EXPR)`

  > T when EXPR is `(ring-get R i)` and R is a BARRIER ring.  >   >    RING-GET MUST NOT BE DECLARED INERT AS AN OPERATOR.  It means two different things:  >   >      (ring-get BARRIER-RING i) -> a barrier.  Carries ordering, not value; gradient is  >                                   exactly zero, same footing as make-async-barrier itself.  >      (ring-get TILE-RING i)    -> a VIEW of slot i.  Its adjoint is slot i of the adjoint  >                                   ring, and the engine already relies on that in  >                                   %ad-tile-base / %tlc-bwd-adj-name.  >   >    Declaring the operator inert would silently zero the gradient of every ring-staged tile —  >    the exact failure mode endeavour 146 Gap 2 removed for rem/mod.  So the distinction is made  >    from the RING's constructor, which *ad-barrier-ring-syms* records.


---
### DEFUN `%AD-REM-OR-MOD-FORM-P`
- **Args**: `(EXPR)`

  > T when EXPR is a two-argument (rem a b) or (mod a b) call.  >    Matched by symbol-NAME so it holds whichever package the kernel's reader interned  >    the operator into.


---
### DEFUN `%AD-WIDENING-CONVERSION-FORM-P`
- **Args**: `(EXPR)`

  > T when EXPR is a conversion to a FLOAT type — `(to-float x)`, `(to-double x)`,  >    `(to-half x)`, `(to-bfloat16 x)`.  >   >    The asymmetry with the INTEGER conversions is mathematical, not arbitrary, and worth  >    stating because the two look alike:  >   >      int -> float   is the IDENTITY on value.  d/dx = 1, so the adjoint passes straight  >                     through.  That is this predicate.  >      float -> int   TRUNCATES.  It is a step function, so d/dx = 0 almost everywhere, and  >                     treating it as gradient-inert is CORRECT rather than a convenience —  >                     which is why %backward-skip-fn-p-145p1's TO-<int-type> suffix rule is  >                     sound where an operator-level claim about, say, rem would not have been.


---
### DEFUN `%AD-HANDLE-WIDENING-CONVERSION-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > Backward rule for a float-widening conversion: d/dx = 1, so `x_adj += v_adj`.  >   >    Endeavor 146: before this, `to-float` had no rule at all and reported  >    `Function TO-FLOAT is not differentiable` — which 132/08 carried as a skip reason  >    describing it, correctly, as a gap the engine simply lacked rather than an MMA limit.  >   >    The `symbolp` guard matches the other math rules: a literal operand has no adjoint to  >    update.  Note that when the argument is itself gradient-inert — a shape query, as in  >    132/08's `(to-float M)` where M comes from outer-dimensions — the adjoint flows into  >    something the walk already skips, and the result is a correct zero reached by the  >    analysis rather than asserted by a special case.


---
### DEFUN `%AD-HANDLE-REM-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > Backward rule for (rem a b) / (mod a b) — endeavor 146 Gap 2.  >   >        rem(a,b) = a - b*q,  q = trunc(a/b)  >        d/da = 1                    ->  a_adj += v_adj  >        d/db = -q = -((a - v)/b)    ->  b_adj += -((a-v)/b) * v_adj  >   >    q is reconstructed from the already-bound result V rather than recomputed, which keeps  >    this EXACT for integers: a - v is exactly b*q, so the division cannot truncate away  >    anything.  Crisp does mathematically accurate derivatives for integer types too; the  >    result being trivially zero downstream is the activeness analysis's conclusion to draw,  >    not this rule's assumption to make.  >   >    MOD shares the formula — it differs from REM only in taking floor rather than trunc for  >    negative operands, and q = (a - v)/b holds for either.  >   >    d/da = 1 holds almost everywhere: rem is piecewise linear with slope 1, discontinuous at  >    multiples of b.  That is the same a.e. footing abs() already stands on.  >   >    Mirrors the shape of the '/' rule below, including the `symbolp` guards — a literal  >    operand has no adjoint to update, which is why the overwhelmingly common `(rem li 8)`  >    emits only the d/da term.  >   >    Before this, rem/mod sat in %backward-skip-fn-p and contributed zero gradient ALWAYS.  >    See that function's docstring for why an entry there was the wrong shape of fix.


---
### DEFUN `%HANDLE-MATH-AND-TRIG-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)`

  > Handles mathematical operations (+, -, *, /) and trigonometric functions (sin, cos).  >    BUG 197 (endeavour 224): unary (- a) has its own rule, d/da = -1.


---
### DEFVAR `*AD-VIEW-ALIAS-MAP*`

  > Alist TEMP -> VIEW-FORM for ANF temps bound to a pure view selector, currently  >    `(ring-get R i)`.  Bound by generate-backward-walk.  >   >    ANF hoists a view out of its enclosing expression:  >   >        (LET ((%ANF-T-3 (RING-GET TILES 0)) (%ANF-T-4 (~ %ANF-T-3 0)))  >          (SET! (~ C 0) %ANF-T-4))  >   >    so the accessor's source is a TEMP rather than the view the engine was taught about in  >    endeavour 138.  This map lets the accessor see through it.


---
### DEFUN `%AD-RESOLVE-VIEW-ALIAS`
- **Args**: `(SYM)`

  > SYM's view form if it is an ANF temp bound to one, else NIL.


---
### DEFUN `%AD-VIEW-ADJOINT`
- **Args**: `(VIEW)`

  > The adjoint of a pure view is THE SAME VIEW OF THE ADJOINT — endeavour 138's rule.  >    `(ring-get TILES 0)` -> `(ring-get TILES_ADJ 0)`.  >   >    Holds because ring-get is address arithmetic with no side effects, so slot i of the  >    adjoint ring IS the adjoint of slot i.  Recurses so a view of a view still works.


---
### DEFUN `%223-SOA-VIEW-CANDIDATES`
- **Args**: `(BODY SOA-PARAMS)`

  > Endeavour 223: (SYM ACC SV) for every 2-element LET binding (SYM (ACC SV)) in BODY where SV is a  >    soa-vector parameter (SOA-PARAMS: alist SV -> struct name) and ACC is m~ for a member m of its  >    struct -- i.e. SYM is bound to a member VIEW (222 D2).  Only LET binding lists are looked at, so a  >    call (f (m~ sv)) is not mistaken for a binding.


---
### DEFUN `%223-COUNT-CAR`
- **Args**: `(SYM FORM)`

  > Endeavour 223: how many conses in FORM have SYM as their CAR -- a binding (SYM ..), a loop  >    variable list (SYM), a call (SYM ..).  Used to prove a view symbol is bound exactly once.


---
### DEFUN `%223-SET!-TARGET-P`
- **Args**: `(SYM FORM)`

  > Endeavour 223: T when FORM contains (set! SYM ..) -- a view symbol that is reassigned.


---
### DEFUN `%223-REWRITE-VIEW-ACCESSES`
- **Args**: `(FORM ALIAS-HT)`

  > Endeavour 223: FORM with every (~ VIEW i), VIEW a key of ALIAS-HT -> (ACC SV), replaced by  >    (ACC SV i).  Reads and set! places alike: (set! (~ ws i) v) becomes (set! (w~ out i) v).


---
### DEFUN `%223-CANONICALIZE-SOA-MEMBER-VIEWS`
- **Args**: `(BODY PARAMS TYPES)`

  > Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses  >    (%224-canonicalize-member-views-core, the src function renamed).  >    Endeavour 224: AoS member views too, and then %224-refuse-whole-struct-element-access -- this is  >    the last canonicalization before ANF, so whatever whole struct element access is left is real.


---
### DEFUN `%223-GET-STRUCT-CANDIDATES`
- **Args**: `(BODY SOA-INPUTS)`

  > Endeavour 223: (BINDING S SV IDX LET-FORM) for every 2-element LET binding (S (get-struct SV IDX))  >    in BODY with SV a soa-vector INPUT (SOA-INPUTS: alist SV -> struct name) and IDX a symbol or an  >    integer literal.  BINDING is the binding cons itself and LET-FORM the enclosing LET, both by  >    identity, so the rewrite can drop exactly that binding.  >    Endeavour 224: (S (~ AV IDX)), an element copy of a vector of structs (AoS) input, too.


---
### DEFUN `%223-MEMBER-ACCESSOR-OF-P`
- **Args**: `(FORM S STRUCT)`

  > Endeavour 223: the accessor m~ when FORM is (m~ S) with m a member of STRUCT, else NIL.


---
### DEFUN `%223-ONLY-MEMBER-READS-P`
- **Args**: `(S STRUCT BINDING BODY)`

  > Endeavour 223: T when every occurrence of S in BODY, apart from its BINDING (by identity), is a  >    member READ (m~ S) -- never the place of a set!, never an argument to anything else, never  >    bare.  Only then is (m~ S) interchangeable with (m~ SV IDX).


---
### DEFUN `%223-REWRITE-GET-STRUCT`
- **Args**: `(FORM ALIAS-HT DROP-BINDINGS)`

  > Endeavour 223: FORM with every (m~ S), S a key of ALIAS-HT -> (SV IDX), replaced by (m~ SV IDX),  >    and every binding cons in DROP-BINDINGS (by identity) removed from its LET.


---
### DEFUN `%223-CANONICALIZE-SOA-GET-STRUCT`
- **Args**: `(BODY INPUTS INPUT-TYPES)`

  > Endeavour 223: the backward pass's BODY with get-struct copies of a soa-vector INPUT turned  >    into member reads:  >        (let (.. (s (get-struct sv i)) ..) .. (x~ s) ..)   ->   (let (..) .. (x~ sv i) ..)  >    so gap 2a's member-read rule (atomic-add! into (x~ sv_GRAD i)) applies.  Sound because sv is an  >    INPUT -- read-only under --differentiate -- so the copy can never go stale.  Conservative, and  >    otherwise a no-op that leaves the honest 'GET-STRUCT is not differentiable' refusal in place:  >    s is the car of exactly one cons (its binding), never set!, and used ONLY as (m~ s); sv is never  >    rebound; IDX is an integer or a symbol that is bound at most once and never set!; dropping the  >    binding must not empty its LET.  >    Endeavour 224: an element copy (s (~ av i)) of a vector of structs (AoS) input too -> (m~ av i).


---
### DEFUN `%223-SCRATCH-SOA-CTOR-PARTS`
- **Args**: `(FORM)`

  > Endeavour 223: (values STRUCT N ADDRESS-SPACE) when FORM constructs a scratch soa-vector --  >    (make-scratch-soa-vector S N [:address-space AS]) as written, or its expansion  >    (%soa-over-scratch S AS N (make-scratch-vector ..)) -- with N an integer.  Otherwise NIL.  >    Endeavour 225: also an AoS scratch tile of a struct, (make-scratch-vector S N [:address-space  >    AS]) (BUG 203), and S a template instance such as (complex float), returned as its instance  >    struct COMPLEX_FLOAT (BUG 204) -- %225-scratch-struct-name.  A make-scratch-vector of a scalar  >    is not a struct tile and stays NIL.


---
### DEFUN `%223-SCRATCH-SOA-USES-OK-P`
- **Args**: `(TILE STRUCT BINDING BODY)`

  > Endeavour 223: T when every occurrence of TILE in BODY, apart from its BINDING (by identity), is  >    an INDEXED member access (m~ TILE i ..) -- read or set! place -- with m a member of STRUCT.  A  >    member view (m~ TILE), a property, an argument or a bare use makes it NIL.  >    Endeavour 225: (fft! TILE ..) and (ifft! TILE ..) are accepted too; the rewrite turns them into  >    (%225-fft-planar! TILE__REAL TILE__IMAG ..).


---
### DEFUN `%223-REWRITE-SCRATCH-SOA`
- **Args**: `(FORM TILES)`

  > Endeavour 223: FORM with each scratch soa-vector in TILES split per member.  TILES is a list of  >    (BINDING TILE STRUCT N AS MEMBER-SYMS), MEMBER-SYMS an alist member-name-string -> new symbol.  >    The binding becomes one (SYM (make-scratch-vector TYPE N :address-space AS)) per member, in  >    place; (m~ TILE i ..) becomes (~ SYM_m i ..).  >    Endeavour 225: (fft! TILE ..) / (ifft! TILE ..) becomes the planar transform over the members'  >    vectors, (%225-fft-planar! SYM_real SYM_imag :inverse INV ..).


---
### DEFUN `%223-CANONICALIZE-SCRATCH-SOA-VECTORS`
- **Args**: `(BODY)`

  > Endeavour 223: the backward pass's BODY with every scratch soa-vector split into one scratch  >    VECTOR per member -- the shortcut of reusing an existing derivative:  >        (let ((tile (make-scratch-soa-vector S 4)) ..) .. (set! (x~ tile i) a) .. (w~ tile j) ..)  >     -> (let ((tile__X (make-scratch-vector float 4)) (tile__W (make-scratch-vector float 4)) ..)  >          .. (set! (~ tile__X i) a) .. (~ tile__W j) ..)  >    Scratch is private to the kernel, so the backward kernel may lay it out as it likes; the  >    scratch-vector A|D (BUG 032's consume/reset, BUG 041's adjoint zeroing, the barriers) then  >    applies unchanged, cross-thread reads included (223/08 is that baseline, on metal).  >    Conservative, otherwise a no-op: TILE is the car of exactly one cons (its LET binding), never  >    set!, used ONLY as (m~ TILE i ..); no new name already occurs in BODY.


---
### DEFUN `%223-TREE-MENTIONS-P`
- **Args**: `(SYM FORM)`

  > Endeavour 223: T when SYM occurs anywhere in FORM.


---
### DEFUN `%187-REFUSE-GRAD-NAME-COLLISIONS`
- **Args**: `(KERNEL-NAME PARAM-NAMES)`

  > BUG 187: signals an error when one of PARAM-NAMES (a kernel's inputs and outputs) is spelled  >    <P>_GRAD, case-insensitively, for another of them P -- the name the backward kernel gives P's  >    gradient.  Otherwise returns NIL.


---
### DEFUN `%223-LOOP-SOA-STRIDE-FORM-P`
- **Args**: `(FORM)`

  > Endeavour 223: T when FORM is (loop-soa-stride SV (VAR) BODY...) with a symbol SV.


---
### DEFUN `%223-CANONICALIZE-LOOP-SOA-STRIDE`
- **Args**: `(BODY PARAMS TYPES)`

  > Endeavour 223: BODY with every (loop-soa-stride SV (VAR) BODY...) whose SV is one of PARAMS of  >    a soa-vector type in TYPES rewritten to (loop-vector-stride (M1~ SV) (VAR) BODY...), M1 the  >    first runtime member of SV's struct -- the rewrite analyze-loop-soa-stride-expression does for  >    the forward.  Any other loop-soa-stride is left alone (and fails as before).


---
### DEFUN `%HANDLE-TILDE-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)`

  > Handles the tilde (~) indexing operation.  >   >    Endeavor 146: the source may be an ANF temp aliasing a VIEW (see *ad-view-alias-map*).  >    Before this, such a source was not a symbol the branches below recognised and the whole  >    `when` simply fell through — dropping the gradient SILENTLY rather than erroring, which is  >    the worst of the two.  A view source now scatters into the same view of the adjoint.  >   >    BUG 188: a tensor input's atomic-add! now narrows the adjoint to the gradient's element type  >    (%188-narrow-to-grad-elem) -- under a double chain a float A_GRAD got an 8-byte f64 atomic.


---
### DEFUN `%HANDLE-SUB-FN-CALL-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN HOF-HANDLER-FN)`

  > Handles differentiable sub-function calls.


---
### DEFUN `%IS-ACCESSOR-P`
- **Args**: `(EXPR)`

---
### DEFUN `%HANDLE-ACCESSOR-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)`

  > Handles record and struct accessors.


---
### DEFUN `%HANDLE-CONSTRUCTOR-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN ADJOINT-MAP)`

  > Handles %CONSTRUCT-STRUCT backward rule.


---
### DEFUN `%SHUFFLE-FORM-OP`
- **Args**: `(EXPR)`

  > The shuffle op keyword if EXPR is a raw shuffle form, else NIL.  Matched by symbol-name,  >    so it does not matter which package the kernel's reader interned the operator into.


---
### DEFUN `%SHUFFLE-FORM-WIDTH-FORM`
- **Args**: `(EXPR)`

  > The width argument of a raw shuffle form, or (warp-size) when it was left to default.


---
### DEFUN `%SHUFFLE-BACKWARD-BASE`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > Emits the adjoint updates for a raw shuffle form bound to V.  See the section header.


---
### DEFUN `%SHUFFLE-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > handles the :idx (broadcast) case 173 refused; everything else unchanged.


---
### DEFUN `%HW-OP-FORM-OP`
- **Args**: `(EXPR)`

  > The endeavour-170 op symbol (public or internal) if EXPR is a hardware math op form, else NIL.  >    Matched by symbol name, so it works whichever package the kernel's reader interned into.


---
### DEFUN `%HW-SPLIT-SINCOS-BINDINGS`
- **Args**: `(FORM)`

  > Rewrite every multi-value binding (S C (op-sincos-approx X)) in FORM -- at any depth, since  >    ANF leaves nested bodies (if / let / dotimes) inside the flat list -- into the two single  >    bindings (S (op-sin-approx X)) and (C (op-cos-approx X)), spliced in its place. A form whose  >    head is an operator (set!, let, ...) is never mistaken for a binding.


---
### DEFUN `%HW-OP-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > Backward rules for the endeavour-170 hardware math ops (v := EXPR). Each operand's adjoint  >    accumulates d(op)/d(operand) * v_adj. Integer operands get promoted adjoints like any integer  >    input. Kinks and ties use the conventions recorded in the endeavour doc (D7-D10); the *-approx  >    derivatives are evaluated with the approx ops themselves (D20). Returns T.


---
### DEFUN `%185-MATH-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN)`

  > Backward rules for the endeavour-185 P1 ops, matched by NAME.  Returns T when EXPR is one of  >    them (the clause handled it), else NIL.  >    Endeavour 206: %mf-block-scale is a constant and %mf-ste is straight-through.


---
### DEFUN `%223-SOA-MEMBER-READ-PARTS`
- **Args**: `(EXPR TENSOR-INPUTS-HT)`

  > Endeavour 223: when EXPR is a member read (m~ sv i ...) of a soa-vector INPUT sv (one in  >    TENSOR-INPUTS-HT, see %gbw-float-tensor-inputs) and m is a member of its struct, returns  >    (values sv accessor indices).  Otherwise NIL.  A 1-arg (m~ sv) -- the member VIEW -- and the  >    properties (length~ sv ...) are not member reads and return NIL.  >    Endeavour 224: a vector of structs (AoS, %224-aos-parts) input too.


---
### DEFUN `%188-TENSOR-GRAD-ELEM-TYPE`
- **Args**: `(TYPE-SPEC)`

  > BUG 188: the element type of the GRADIENT of a tensor-like input of TYPE-SPEC -- the element of  >    its float-promoted adjoint type, canonicalized (as %ad-promotes-to-double-p reads it).  NIL when  >    it cannot be told.


---
### DEFUN `%188-NARROW-TO-GRAD-ELEM`
- **Args**: `(VALUE ELEM-TYPE)`

  > BUG 188: VALUE (an adjoint expression) as it must be atomic-added into a gradient element of  >    ELEM-TYPE.  Under a DOUBLE adjoint chain (*ad-any-output-double*, endeavour 124 C) a FLOAT  >    element gets (to-float VALUE): unlike set!, atomic-add! does not narrow, and an f64 atomic into  >    a float array writes 8 bytes over a 4-byte element (and is misaligned at odd indices).  >    Otherwise VALUE unchanged.


---
### DEFUN `%223-SOA-GRAD-MEMBER-TYPE`
- **Args**: `(SV-TYPE ACC)`

  > Endeavour 223 / BUG 188: the type of member ACC (an accessor m~) in the GRADIENT of a soa-vector  >    of SV-TYPE -- i.e. in S_ADJ, where an int member's adjoint is a float.  NIL when not found.  >    Endeavour 224: a vector of structs (AoS) too -- the member's type in S_ADJ.


---
### DEFUN `%223-HANDLE-SOA-MEMBER-READ-BACKWARD`
- **Args**: `(V EXPR EMIT-FN LOCAL-ADJ-FN TENSOR-INPUTS-HT)`

  > Endeavour 223: the backward of v := (m~ sv i) for a soa-vector input sv -- exactly the tensor  >    input rule of %handle-tilde-backward with the member accessor in place of ~:  >        (atomic-add! (m~ sv_GRAD i) v_adj)  >    sv_GRAD is (soa-vector S_ADJ ..) (E1); S_ADJ has the same member accessors.  Atomic for the same  >    reason as a tensor input: several threads may read the same element.  >    BUG 188: v_adj is narrowed to the S_ADJ member's type (a double chain into a float member).


---
### DEFUN `%HANDLE-SINGLE-VALUE-BACKWARD`
- **Args**: `(V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN
              (ERROR-ON-UNKNOWN T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)`

  > Generates backward-pass adjoint updates for a single ANF binding (v := expr).


---
### DEFUN `%VALUE-IF-P`
- **Args**: `(EXPR)`

  > T if EXPR is a value-producing conditional: if / if+ / when / when+ /  >    unless / unless+.


---
### DEFUN `%VALUE-LET-P`
- **Args**: `(EXPR)`

  > T if EXPR is a value-producing LET.


---
### DEFUN `%FORMS->PROGN`
- **Args**: `(FORMS)`

  > NIL for no forms, the single form, else a (progn ...) wrapper.


---
### DEFUN `%BACKWARD-VALUE-EXPR`
- **Args**: `(V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN
              (ERROR-ON-UNKNOWN T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)`

  > Backward-AD for a VALUE expression EXPR whose result is bound to V (so V's  >    adjoint is the incoming seed). Endeavor 124 A1: handles the symbol-copy and  >    literal cases plus compound value exprs (if / let), recursing; leaf exprs  >    (math, ~, calls, accessors) delegate to %handle-single-value-backward.


---
### DEFUN `%HANDLE-VALUE-IF-BACKWARD`
- **Args**: `(V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN
              (ERROR-ON-UNKNOWN T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)`

  > Backward for a value-producing (if[+]/when[+]/unless[+] COND THEN ELSE): the  >    result adjoint V_adj flows into whichever branch was taken. Emits a plain `if`  >    mirroring the forward (the uniform-ness of if+ is irrelevant to the backward),  >    each arm carrying its value's chain-rule contribution into V_adj.


---
### DEFUN `%HANDLE-VALUE-LET-BACKWARD`
- **Args**: `(V EXPR ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN &KEY HOF-HANDLER-FN
              (ERROR-ON-UNKNOWN T) TENSOR-INPUTS-HT SCRATCH-TILE-SYMS)`

  > Backward for a value-producing (let (BINDS) ... BODY-EXPR): the let's value is  >    V. Recompute BINDS (forward), declare BRANCH-LOCAL adjoints for the bind temps,  >    push V_adj through BODY-EXPR, then push each bind temp's adjoint through its rhs.  >    The local adjoints are scoped to the emitted let so they don't collide with the  >    global adjoint-map / top-level adjoint declarations. Endeavor 124 A1.  >   >    NOTE: zero-inits the local adjoints with 0.0 (float). Double-chain interaction  >    is deferred to the mixed-precision pass (Phase C).


---
### DEFUN `%COLLECT-LOCALLY-BOUND-VARS`
- **Args**: `(BODY-FORMS)`

  > Returns a list of distinct symbols introduced as bindings anywhere  >    inside BODY-FORMS (a list of forms).  Includes single-value bindings  >    `(v expr)`, multi-value bindings `(v0 v1 ... expr)`, the induction var  >    of nested DOTIMES, and the bound vars of nested LET.  Recurses through  >    LET / DOTIMES / IF / PROGN / WHEN / UNLESS bodies.  SET! and DECLARE  >    introduce no bindings, so they are not scanned.  Used by the AD walker  >    to identify adjoint allocas that must be reset at the top of each  >    backward loop iteration.


---
### DEFUN `%IS-TENSOR-ALIAS`
- **Args**: `(SYM)`

---
### DEFUN `%HAS-EXPLICIT-N`
- **Args**: `(ARGS)`

---
### DEFUN `%PROMOTE-SCRATCH-INIT-FOR-AD-BASE`
- **Args**: `(INIT)`

  > Promotes the type in a make-scratch-* form to its float adjoint equivalent.  >    E.g., (make-scratch-vector ulong 4) -> (make-scratch-vector double 4).  >   >    Endeavour 163 path (a): a 16-BIT FLOAT element promotes to FLOAT for the same reason an  >    integer one does -- an adjoint accumulates many contributions and must not do so in fp16.  >    It is also what makes the gradient scatter an fp32 atomic, which is the only kind BMG's  >    SPIR-V reader will load.


---
### DEFUN `%PROMOTE-SCRATCH-INIT-FOR-AD`
- **Args**: `(INIT)`

  > MAKE-SCRATCH-CELL is handled directly; every other scratch form defers to the  >    original.  A cell has no tensor spec to canonicalise (BUG 047).


---
### DEFUN `%AUGMENT-SCRATCH-ADJ-BINDINGS`
- **Args**: `(BINDINGS KERNEL-PKG)`

  > For each binding (var (make-scratch-X ...)), inject a paired (var_ADJ (make-scratch-X ...))  >    binding right after.  For other bindings, pass through unchanged.  Promotes element type  >    (e.g., ulong -> double) so gradients use correct FP precision.  >   >    Endeavor 145 P3b: MAKE-REGISTER-TILE joins the list, so a register accumulator declared in  >    a NESTED let gets its paired adjoint tile the same way a scratch tile does.  (A top-level  >    register tile is handled by the scratch-adj-bindings collection in generate-backward-walk.)  >   >    Endeavor 138 rings: the RING constructors join too.  A ring is rank+1 scratch, so its adjoint  >    is simply a ring of the same shape, and (ring-get R_ADJ i) is then the adjoint of  >    (ring-get R i) — see %tlc-bwd-adj-name.  Note the BARRIER ring (make-async-barrier-ring) is  >    deliberately NOT here: barriers are gradient-inert scheduling objects, and a barrier argument  >    reaches the backward only as a :barrier key-arg, which the load/store-tile-at clauses ignore.


---
### DEFUN `%TLC-BWD-ADJ-NAME`
- **Args**: `(SYM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)`

  > Returns the backward-pass adjoint for a forward tile argument SYM:  >      - SYM in INPUTS or OUTPUTS   → <SYM>_GRAD  (kernel param)  >      - other symbol (let-bound)   → <SYM>_ADJ   (direct intern; NOT via local-adj-fn, which  >        would add the sym to the adjoint-map and make the wrapping let scalar-initialize it —  >        wrong for a tensor adjoint.  The auto-allocated <var>_ADJ make-scratch-* binding is the  >        only initializer needed.)  >      - a VIEW form (ring-get R i) → the same view of R's adjoint, (ring-get <R-adj> i).  >   >    The view case is endeavor 138's rings.  ring-get is a pure view selector — address  >    arithmetic, no side effects — so slot i of the adjoint ring IS the adjoint of slot i, and  >    recursing on the ring lets the ordinary %load-tile-at-bwd / %store-tile-at-bwd edges apply  >    with no new machinery.  Recursion (rather than a single level) costs nothing and keeps the  >    rule true for a view of a view.  >   >    Anything else is a compound target we have no adjoint rule for.  That now raises a message  >    naming the form instead of letting symbol-name signal `The value (RING-GET ...) is not of  >    type SYMBOL`, which told the user nothing about what to do.  >   >    Endeavour 196: a converted tile as a store source is refused (D-196-12).


---
### DEFUN `%TLC-EXTRACT-TRANSPOSE-KEY`
- **Args**: `(KEY-ARGS)`

  > Returns the value of :transpose in KEY-ARGS, or NIL if absent.


---
### DEFUN `%AD-LITERAL-SYMBOL-P`
- **Args**: `(SYM)`

  > Endeavour 178.  T if SYM is a Crisp typed literal spelled as a symbol (2ul, 1.5f, -3.0d): the CL  >    reader interns those as symbols, so they must not be given an adjoint.


---
### DEFUN `%AD-LOOP-CARRIED-TAINTED`
- **Args**: `(BODY LOCAL-VARS)`

  > Endeavour 178.  The variables of a loop BODY whose value depends on a LOOP-CARRIED one: every  >    symbol a scalar SET! in BODY writes that is not bound inside the loop (not in LOCAL-VARS), closed  >    over the body's bindings -- a binding (x e) whose E mentions a tainted symbol taints X.


---
### DEFUN `%AD-STALE-PRIMAL-READS`
- **Args**: `(FORMS TAINTED)`

  > Endeavour 178.  The TAINTED primal symbols the emitted backward FORMS read outside a LET binding's  >    value (where the primal replay recomputes them).  Head positions are skipped: they name operators.


---
### DEFUN `%AD-CHECK-LOOP-CARRIED-PRIMALS`
- **Args**: `(BINDING BODY LOCAL-VARS BACKWARD-FORMS)`

  > Endeavour 178.  Refuse a loop whose backward body reads a loop-carried primal.  The backward  >    replays a loop in FORWARD order and does not re-run the loop's SET!s, so such a primal is STALE:  >    the gradient would be silently wrong.  A linear fold (p := p + x) reads none and passes.  >    BUG 212: the message names the user's variable, not the version symbol (p%R1) BUG 212's pass made.


---
### DEFUN `%223-SOA-MEMBER-PLACE-PARTS`
- **Args**: `(PLACE)`

  > Endeavour 223 gap 2b: when PLACE is a member place (m~ sv i ...) and sv is a kernel parameter  >    whose type (from *195-ad-param-types*, bound by generate-backward-walk) is a soa-vector and m  >    is a member of its struct, returns (values sv accessor indices).  Otherwise NIL.  The 1-arg  >    member VIEW (m~ sv) is not a place and returns NIL.  >    Endeavour 224: a vector of structs (AoS, %224-aos-parts) parameter too.


---
### DEFUN `%GFW-PROCESS-SET!`
- **Args**: `(FORM EMIT-FN LOCAL-ADJ-FN INPUTS OUTPUTS SCRATCH-TILE-SYMS
              INTERMEDIATE-ZERO KERNEL-PKG)`

  > Backward of a SET! statement.  >      (set! (~ OUT i..) v)      -- OUT an output: v_adj += OUT_GRAD[i..]  >      (set! (~ IN i..) v)       -- IN an input: refused (only outputs may be written)  >      (set! (~ TILE i..) v)     -- a scratch tile: v_adj += TILE_ADJ[i..], then TILE_ADJ[i..] := 0  >      (set! (m~ SV i..) v)      -- ENDEAVOUR 223: SV a soa-vector OUTPUT: v_adj += (m~ SV_GRAD i..);  >                                   SV a soa-vector INPUT: refused, as for (~ IN ..).  >      (set! V x)                -- ENDEAVOUR 178: a scalar local.  x_adj += V_adj, then V_adj := 0  >                                   (V is overwritten, so its adjoint before the write is zero).  >    A scalar set! reaches here only where BUG 100's versioning could not turn it into a binding --  >    in practice a LOOP-CARRIED variable; see %ad-check-loop-carried-primals for the limit.


---
### DEFPARAMETER `*AD-SLM-SCRATCH-CTORS*`

  > Constructors whose bindings allocate a fill-tile-able SLM TENSOR.  >   >    A WHITELIST on purpose.  The bindings in a backward LET also include  >    things that must NOT be filled: make-async-barrier / -ring bindings are  >    mbarrier objects with their own initialisation, not tensors, and  >    make-register-tile lives in the GRF — it already receives an explicit 0.0  >    init from %mma-ad-adj-init, and after %explode-register-tiles there is no  >    whole-tile symbol left for fill-tile to name.  A blacklist would silently  >    swallow each new allocator as it is added; this fails closed instead.


---
### DEFUN `%AD-BACKWARD-SLM-ZERO-FORMS`
- **Args**: `(BINDINGS)`

  > Prologue forms zeroing every compiler-allocated SLM scratch object in  >    BINDINGS, followed by a single sync-workgroup.  NIL when there are none.  >   >    EVERY such object, not only the AD-minted `<var>_ADJ` ones.  See the  >    header note: the narrow rule obliges every future allocation to be  >    classified correctly forever, and BUG 041 is that obligation going unmet.  >   >    BINDINGS must be the bindings actually being EMITTED (post  >    %ad-rewrite-primal-bindings), not the pre-rewrite list: a rewritten primal  >    binding may no longer be an SLM allocation at all.  >   >    Safe with respect to primal replay.  These forms run at the head of the  >    LET body, before any replay stages data into a tile, and per BUG 037 a  >    replayed primal reads from its ORIGINAL GLOBAL source rather than from  >    inherited SLM — so nothing downstream depends on the prior contents.


---
### DEFUN `%GFW-PROCESS-LET`
- **Args**: `(FORM EMIT-FN PROCESS-FORM-FN BINDINGS AUGMENTED-BINDINGS BODY)`

  > BUG 037: the replayed primal bindings now read staged tiles from their ORIGINAL GLOBAL source  >    instead of from the (empty) tile, and an unrecoverable primal that the backward actually uses  >    is a hard error rather than a silent zero.  >   >    BUG 041 (endeavor 147): every SLM scratch object this LET allocates is  >    zeroed before the backward body runs.  See the header note above  >    %ad-backward-slm-zero-forms -- shared memory is not guaranteed zero on any  >    backend, and under CUDA it demonstrably is not.  >   >    ENDEAVOUR 149: if a primal this LET could not resolve is filled by statements in  >    THIS scope's forward body, re-run them here, ahead of the backward body.  The  >    replay is spliced in directly and never handed to PROCESS-FORM-FN -- it is primal  >    recomputation, not something to differentiate a second time.  >   >    BUG 212: when this let binds a version %bug212-version-scalar-writes minted for a statement that  >    set!s a scalar, that statement is re-run (sliced) here too, after the tile replay, so the  >    backward body sees the scalar's value after it (%bug212-scope-statement-replay).


---
### DEFUN `%GFW-PROCESS-DOTIMES`
- **Args**: `(FORM EMIT-FN PROCESS-FORM-FN BINDING BODY LOCAL-VARS ADJOINT-MAP
              INTERMEDIATE-ZERO)`

  > Unchanged except that it publishes the loop variable in *ad-loop-vars* while walking the  >    body, so a VJP dispatched inside can ask what coordinate it is being evaluated at.  A  >    pipelined ring operand needs this: its primal lives at the CONSUMING iteration, and the  >    forward's load sites record other stages' origins.  >   >    ENDEAVOUR 149: a tile re-staged each iteration has no single primal value, so its replay  >    belongs HERE -- inside the loop body, ahead of the consumers, evaluated afresh for each  >    value of the loop variable.  That falls out of emitting at this scope: the replayed  >    statements close over BINDING exactly as the forward's did.  >   >    ENDEAVOUR 172: emits the forward loop's own head (less any +), so a dec-times / by-factor /  >    power-step loop replays with its own iteration sequence rather than as a dotimes.  >   >    ENDEAVOUR 178: refuses a loop whose backward body would read a STALE loop-carried primal  >    (%ad-check-loop-carried-primals) -- a nonlinear fold over a variable set! across iterations.


---
### DEFUN `%GFW-PROCESS-IF`
- **Args**: `(FORM EMIT-FN PROCESS-FORM-FN COND-FORM THEN-FORM ELSE-FORM)`

  > Backward of (if COND THEN ELSE): each branch walked on its own, emitted under the same condition.  >    BUG 212: refuses a conditional that set!s a replayed version when a branch's derivative reads the  >    value before the update (%bug212-check-conditional-replay).


---
### DEFUN `%AD-INLINE-LITERAL-SHAPE-TEMPS`
- **Args**: `(FLAT-ANF)`

  > Substitute every ANF temp bound to a literal list of integers with that literal.  >   >    `(%ANF-T-1 (64 64))` makes %ANF-T-1 a SHAPE, not a value -- the AD engine's shape  >    maps require literals and a backward cannot reference a forward-only temp.  A  >    binding is only inlined when its value is a non-empty list of integers, which no  >    call form can be (a call's head is a symbol).  >   >    The temp's OWN binding is left intact -- rewriting its left-hand side would produce  >    the malformed `((64 64) (64 64))`.  Leaving the now-dead binding is harmless: the  >    backward contains only what the walk emits.


---
### DEFUN `%AD-CANONICALIZE-WGMMA`
- **Args**: `(FORM)`

  > Rewrite Hopper wgmma forms to their synchronous MMA equivalents for the backward walk.  >   >      (V (make-wgmma-accumulator T (M N) INIT))  >        -> (V (make-register-tile T (M N) INIT))  >   >      (wgmma-accumulate-via-tile (WM WN WK) D A B ...)  >        -> (mma-accumulate-via-tile (NM NN NK) D A B ...)  >   >    where (NM NN NK) is %spv-mma-shape -- the active profile's NATIVE instruction shape.  >    The wgmma argument is a WARPGROUP TILE shape and is not a legal sync-MMA instruction  >    shape; substituting the native one is what makes the emitted backward compilable.  >    The VJP takes Mt/Nt/Kt from the tiles' dims-map entries, never from this argument,  >    so tile geometry and the derivative are unaffected.  >   >    Trailing keys (:swizzle and friends) are preserved; the via-tile VJP destructures  >    (SHAPE C A B &rest ignored).  >   >    Structural no-op for any kernel without wgmma.


---
### DEFUN `%AD-REGISTER-RING-DIMS-MAP`
- **Args**: `(FLAT-ANF)`

  > Alist SYM -> (d0 d1) for every `(make-register-tile-ring T (D0 D1) ...)` binding.  >   >    Must be computed from the ORIGINAL anf, BEFORE %ad-canonicalize-register-rings turns  >    these into scratch rings -- afterwards they are indistinguishable from rings the user  >    really wrote as scratch, whose extents must be left alone.


---
### DEFUN `%AD-NORMALIZE-RING-VIEW-EXTENTS`
- **Args**: `(FORM RING-DIMS)`

  > Replace `(~ (extents~ (ring-get RING I)) J)` with RING's compile-time per-slot extent J,  >    emitted as `(to-ulong N)`, for every RING in RING-DIMS.  >   >    Every slot of a ring has the ring's element shape (138), so the slot index is irrelevant  >    to the answer and is not examined.  The ULONG wrap is required for the same reason as in  >    %ad-normalize-register-extents: these reads sit inside `(* (to-ulong G) <extent>)`.  >   >    No-op when RING-DIMS is empty.


---
### DEFUN `%AD-CANONICALIZE-REGISTER-RINGS`
- **Args**: `(FORM)`

  > Rewrite `(make-register-tile-ring T (M N) :ring-count N :operand :a)` to  >    `(make-scratch-matrix-ring T (M N) :ring-count N)` for the backward walk.  >   >    A ring of MMA operand tiles has the same adjoint requirement a single operand tile  >    has (Gap 4): every consumer indexes the adjoint as memory.  A ring being rank+1  >    scratch, the scratch matrix ring is that answer one dimension up, and it is a form  >    the AD engine has understood since 138.  >   >    :operand is dropped -- it picks a GRF fragment layout, which scratch has no use for.  >    :ring-count is kept; it is the ring's real depth.  >   >    The replacement symbol is resolved in :crisp.compiler, where the defmacro lives, so  >    the analyzer actually macroexpands what we emit.  >   >    Structural no-op for any kernel without register-tile rings.


---
### DEFUN `%AD-REGISTER-TILE-DIMS-MAP`
- **Args**: `(FLAT-ANF)`

  > Alist SYM -> (d0 d1 ...) for every `(V (make-register-tile T (D0 D1) INIT ...))`  >    binding anywhere in FLAT-ANF, including nested bodies.  >   >    Deliberately NARROWER than %mma-ad-tile-dims-map: only register tiles, because only  >    they lose their binding before the backward is analysed.  Scratch tiles keep their  >    runtime extents~ and must be left exactly as they are.


---
### DEFUN `%AD-NORMALIZE-REGISTER-EXTENTS`
- **Args**: `(FORM REG-DIMS)`

  > Replace every `(~ (extents~ TILE) I)` where TILE is a register tile in REG-DIMS  >    with its compile-time extent, emitted as `(to-ulong N)`.  >   >    The ULONG wrap is required: extents~ yields ULONG and these reads sit inside  >    `(* (to-ulong G) <extent>)`, while a Lisp integer literal reads as Crisp INT --  >    a bare literal gives `Cannot operate on ULONG and INT`.  >   >    Any form that does not match is returned structurally unchanged, so this is a  >    no-op for every kernel with no register tiles.


---
### DEFUN `%AD-CANONICALIZE-WARP-SPECIALIZATION`
- **Args**: `(FORM)`

  > Rewrite every `(with-warp-specialization ...)` in FORM to the warp-id-gated let/if that  >    the ANALYZER produces — by calling the analyzer's own %lower-warp-specialization rather  >    than re-implementing it.  >   >    WHY THE WALK NEEDS THIS.  with-warp-specialization is not a macro; it is handled by  >    analyze-with-warp-specialization-expression, and the AD walk runs BEFORE semantic  >    analysis.  So the walk sees the raw construct and reads a role block `(:consumer ...)`  >    as a call to a function named CONSUMER — which is exactly the error 139/02, /05 and /06  >    reported, and why they were mislabelled 'warp specialization is forward-only'.  >   >    REUSE, NOT SUBSTITUTION — the distinction matters and the two live side by side in this  >    chain.  %ad-canonicalize-wgmma SUBSTITUTES: the backward deliberately uses a different  >    instruction from the forward (sync MMA rather than warpgroup-async), because a backward  >    is under no obligation to schedule itself the way its forward did.  Warp specialization  >    is the opposite case: the backward wants the SAME expansion the forward gets, just  >    earlier.  Calling the analyzer's lowering is what keeps the two paths from drifting; a  >    second hand-written copy here would eventually produce a gradient that is correct for a  >    kernel nobody runs.  >   >    Recurses into the result so a nested construct is lowered too; terminates because the  >    lowered form no longer has WITH-WARP-SPECIALIZATION at its head.


---
### DEFUN `%AD-NORMALIZE-ANF-FOR-BACKWARD`
- **Args**: `(FLAT-ANF)`

  > Apply every backward-walk ANF normalization, in the one order that works.  >   >      1. literal shape temps -> inlined       (%ad-inline-literal-shape-temps)  >      2. wgmma -> sync MMA                    (%ad-canonicalize-wgmma)  >      3. register ring VIEW extents~ -> literals  >                                              (%ad-normalize-ring-view-extents)  >      4. register-tile ring -> scratch ring   (%ad-canonicalize-register-rings)  >      5. register-tile extents~ -> literals   (%ad-normalize-register-extents)  >   >    NOTE: with-warp-specialization is NOT normalized here.  It has to be lowered before  >    anf-transform runs (see the call to %ad-canonicalize-warp-specialization in  >    src/macros.lisp), because ANF would otherwise hoist its role bodies out and lose the  >    warp gating entirely — by the time this function sees flat-anf the damage is done.  >   >    ORDER, and why each constraint is real:  >   >    (1) FIRST, so every shape test below sees literals rather than ANF temps.  Only  >        make-register-tile is on the ANF converter's opaque-argument list, so a wgmma  >        accumulator's dims arrive as `(%ANF-T-1 (64 64))` and every shape map — which  >        tests `(every #'integerp dims)` — would reject them.  >   >    (3) MUST precede (4).  Once a register-tile ring has become a scratch ring it is  >        indistinguishable from one the user actually wrote, and a genuine scratch ring's  >        binding DOES survive into the backward, so its runtime extents~ must be preserved.  >        Devirtualizing those would change specs that pass for the right reason (138, 145/18).  >   >    (2) precedes (5) for the mirror-image reason: a wgmma accumulator is a make-register-tile  >        by then, so it must be in the register-tile map that (5) builds.  >   >    Returns FLAT-ANF structurally unchanged for any kernel using none of these forms.


---
### DEFUN `%AD-RING-CTOR-BINDINGS`
- **Args**: `(FLAT-ANF)`

  > Alist SYM -> CONSTRUCTOR for every ring binding in FLAT-ANF.  >   >    Run on the CANONICALIZED anf, so register-tile rings have already become scratch  >    matrix rings and only the scratch ring constructors need matching here.


---
### DEFUN `%AD-FORM-MENTIONS-P`
- **Args**: `(FORM SYM)`

  > T if SYM occurs anywhere in FORM.


---
### DEFUN `%AD-ZERO-BACKWARD-SLM`
- **Args**: `(BACKWARD)`

  > Prepend SLM zeroing to BACKWARD's outer LET.  Returns BACKWARD unchanged  >    when it is not a LET or allocates no SLM scratch.  See the BUG 041 header  >    above.


---
### DEFUN `%AD-ENSURE-RING-ADJ-BINDINGS`
- **Args**: `(BACKWARD FLAT-ANF KERNEL-PKG)`

  > Add a paired `<RING>_ADJ` binding to BACKWARD's outer LET for every ring the backward  >    NAMES but does not BIND.  >   >    Only rings actually mentioned get a binding, so a kernel whose backward never touches  >    a ring is returned untouched.  >   >    The adjoint is the forward ring's own constructor, used verbatim: a ring adjoint is a  >    ring of identical shape, which is what makes `(ring-get R_ADJ i)` the adjoint of  >    `(ring-get R i)` (see %tlc-bwd-adj-name).  Deliberately NOT routed through  >    %mma-ad-adj-init -- its %promote-scratch-init-for-ad branch does not understand ring  >    constructors and reduces them to the stub type `(TENSOR FLOAT)`.  No promotion is  >    needed regardless: these rings are float already.  >   >    BUG 041 (endeavor 147): also runs %ad-zero-backward-slm on the way out.


---
### DEFUN `%GBW-RECORD-TEMP-ENTRIES`
- **Args**: `(FLAT-ANF KERNEL-PKG)`

  > Every (TEMP (%construct-struct RECORD ...)) binding in FLAT-ANF whose RECORD is a record or struct,  >    as (TEMP . ((FIELD-NAME . TEMP_FIELD_ADJ) ...)) -- the per-field adjoint names of a record temp.


---
### DEFUN `%GBW-RECORD-FIELD-ADJS-TABLE`
- **Args**: `(RECORD-TEMP-ENTRIES)`

  > *RECORD-PARAM-FIELD-ADJS* (the kernel's record PARAMETERS) merged with RECORD-TEMP-ENTRIES (its  >    record TEMPS) into one fresh EQ table, or NIL when there is neither.


---
### DEFUN `%GBW-BASEPTR-SOURCES`
- **Args**: `(FLAT-ANF)`

  > Endeavor 123 (FFI-AD): each pointer temp bound via (T (base-ptr~ SRC)) -> SRC, so a foreign call's  >    pointer argument can route its shadow to <SRC>_GRAD.


---
### DEFUN `%GBW-FLOAT-TENSOR-INPUTS`
- **Args**: `(INPUTS INPUT-TYPES)`

  > The kernel inputs whose type is a float tensor, as an EQ table INPUT -> TYPE.  >    Endeavour 223: a soa-vector input too.  Like a tensor input it has a <sv>_GRAD buffer (E1: the  >    same view over S_ADJ), so it must never mint a SCALAR adjoint, and its member reads (m~ sv i)  >    route into (m~ sv_GRAD i) -- see %223-soa-member-read-parts.  >    Endeavour 224: a vector of structs (AoS) input too: <av>_GRAD is a vector of S_ADJ.


---
### DEFUN `%GBW-SCRATCH-TILE-SYMS`
- **Args**: `(FLAT-ANF)`

  > Bug 032: the symbols bound via make-scratch-vector / -matrix / -tensor / -cell anywhere in  >    FLAT-ANF, as an EQ table SYM -> T, so the `~` and SET! backward cases can route indexed accesses on  >    them to their _ADJ tensor instead of polluting the scalar adjoint-map.


---
### DEFUN `%GFW-HOF-INLINE-BACKWARD`
- **Args**: `(FN ARGS V ADJOINT-MAP EMIT-FN LOCAL-ADJ-FN SCRATCH-TILE-SYMS)`

  > Differentiates a call (V := (FN ARGS...)) of a higher-order function by INLINING it: the HOF's body  >    is instantiated with the concrete function argument, ANF-flattened, and walked backwards here, its  >    return variables seeded with V's adjoint.  Nested HOF calls recurse with the same context.


---
### DEFUN `%GFW-TILE-AT-BACKWARD-FORM`
- **Args**: `(BWD-NAME FORM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)`

  > Phase 1c: the backward of a LOAD-TILE-AT (BWD-NAME %LOAD-TILE-AT-BWD) or STORE-TILE-AT  >    (%STORE-TILE-AT-BWD) statement FORM -- (BWD (adj (second FORM)) (adj (third FORM)) ORIGINS  >    [:transpose V]).  The two forward forms share this shape: load is (SRC TILE ...), store is  >    (TILE DEST ...), and their backwards take the two adjoints in that same order.


---
### DEFUN `%GFW-REGISTER-TILE-STORE-BACKWARD-FORM`
- **Args**: `(FORM INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)`

  > Endeavor 145 P3b: the backward of storing a REGISTER accumulator tile -- seed the accumulator's  >    adjoint from the destination's, fragment by fragment.  The origin coords are unscaled first: the  >    store-tile macro multiplied the tile-ID by (~ (extents~ TILE) i), which is meaningless for a  >    register tile -- the tile-ID inside is what we want.


---
### DEFUN `%GFW-WHEN-UNLESS-AS-IF`
- **Args**: `(FORM)`

  > Bug 032 fix part 2: (when C B...) as (if C B' nil) and (unless C B...) as (if C nil B'), where B' is  >    the body as one form (a PROGN when it has several).  WHEN and UNLESS were not handled by the AD  >    walker, so any forms inside them (including the load/store-tile-at inner body's set!s after  >    workgroup-stride expansion) were silently dropped; the IF case handles the rest.


---
### DEFUN `%GFW-PROCESS-VOID-SUB-FN-CALL`
- **Args**: `(FORM EMIT-FN PROCESS-FORM-FN LOCAL-ADJ-FN)`

  > BUG 038: the backward of an ordinary differentiable SUB-FUNCTION called as a VOID STATEMENT.  >    Prefers INLINING the callee's body: it needs no companion, so it is immune to every way companion  >    generation can quietly decline, and it gives the body's statements (load-tile above all) the same  >    treatment they would get in a kernel.  Falls back to the companion when there is no body to inline  >    -- notably FFI, and recursion.  Void, so there is no return seed.


---
### DEFUN `%GFW-PROCESS-MULTI-VALUE-BINDING`
- **Args**: `(FORM EMIT-FN LOCAL-ADJ-FN)`

  > The backward of a multi-value binding (V1 V2 ... (FN ARGS...)) whose FN is a registered  >    differentiable function: one backward call seeded with every result variable's adjoint.  A  >    foreign FN (Endeavor 123, FFI-AD) routes through the shadow-aware emitter.


---
### DEFUN `%GBW-EMIT-INPUT-GRAD-WRITES`
- **Args**: `(INPUTS INPUT-TYPES ANY-OUTPUT-DOUBLE KERNEL-PKG EMIT-FN
              LOCAL-ADJ-FN)`

  > After the reverse walk: write each scalar / cell input's adjoint to its <INPUT>_GRAD.  Tensor (and,  >    endeavour 223, soa-vector) inputs are written by the walk itself.  Endeavor 124 (AD issues) C: under ANY-OUTPUT-DOUBLE the adjoint  >    runs in double, but a float/small-int input's grad cell is float -- down-cast at the write to match.


---
### DEFUN `%GBW-ASSEMBLE-BACKWARD`
- **Args**: `(ADJOINT-MAP BACKWARD-FORMS FLAT-ANF INPUTS INPUT-TYPES
              ANY-OUTPUT-DOUBLE KERNEL-PKG)`

  > The backward AST: one LET binding every adjoint the walk named (zeroed at its type) and the paired  >    <var>_ADJ scratch for each make-scratch-* / make-register-tile binding, around BACKWARD-FORMS (which  >    were pushed, so they are reversed here).  Then the Endeavour 146 ring-adjoint fixup, the  >    Endeavour 149 top-level primal replay, and dead-scratch pruning.  >    Endeavour 225 (BUG 209): also plans the replay of the top-level statements that fill a scratch  >    tile a top-level primal binding reads (*225-top-level-replay*, %225-plan-top-level-replay).


---
### DEFVAR `*195-AD-PARAM-TYPES*`

  > Endeavour 195.  Alist (PARAM-SYM . TYPE-SPEC) of the kernel being differentiated, bound around  >    generate-backward-walk so a VJP can ask a place's element type (the VJP context carries none).


---
### DEFUN `%REFUSE-INTEGER-MMA-BACKWARD`
- **Args**: `(FORM)`

  > Refuses a differentiated kernel holding an integer accumulator.  The backward of C = A.B multiplies  >    float adjoints by the operands, and no hardware form takes float and int8 together, so nothing can  >    lower it.  Without this PTX compiled a _grad kernel that nobody had validated, and SPIR-V died in  >    llvm-spirv with only an exit code.


---
### DEFUN `%210-FLOATING-TRANSFORM-P`
- **Args**: `(FN-FORM)`

  > Endeavour 210 (F-210-2).  T when FN-FORM (a store's :transformF) can carry a gradient: a #'NAME  >    whose registered signature returns a floating type, or anything whose signature is unknown (refused  >    rather than silently mis-differentiated).  An integer function (111/08's ulong double-val) carries  >    no gradient, so its store differentiates as before.


---
### DEFUN `%210-FIND-STORE-TRANSFORM`
- **Args**: `(FORM)`

  > Endeavour 210 (F-210-2).  The first (store-tile ..) / (store-tile-at ..) form inside FORM whose  >    options carry a floating :transformF (%210-floating-transform-p), or NIL.


---
### DEFUN `GENERATE-BACKWARD-WALK`
- **Args**: `(FLAT-ANF INPUTS OUTPUTS INPUT-TYPES OUTPUT-TYPES &KEY KERNEL-PKG)`

  > Walks an ANF body backwards to accumulate adjoints.  >    Phase 1c: adds LOAD-TILE-AT / STORE-TILE-AT clauses to process-form  >    that emit %load-tile-at-bwd / %store-tile-at-bwd with the correct  >    adjoint symbols.  Also extends the LET case to auto-allocate paired  >    <var>_ADJ scratch tensors for make-scratch-* bindings.  >   >    Bug 032 fix: SET! on a local-scratch tile (target neither input nor  >    output) now emits a proper consume + reset pair so the RHS chain rule  >    propagates through tile mutations.  >   >    Endeavor 146: FLAT-ANF is normalized before anything reads it, and the assembled  >    backward gets one fixup on the way out.  See %ad-normalize-anf-for-backward for what  >    the normalizations are and why their order matters, and %ad-ensure-ring-adj-bindings  >    for the gap the fixup covers (the top-level adjoint collection below does not know the  >    ring constructors, so a ring bound at kernel top level otherwise gets no adjoint).  >    Endeavour 204: refuses an integer MMA first (no gradient through integers).  >    Endeavour 210 (F-210-2): a store with a floating :transformF is REFUSED first -- the  >    store-tile(-at) backward never read its options, so the gradient would ignore the function.


---
### DEFUN `%CRISP-FLOAT-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC (possibly a type alias) resolves to a Crisp  > float-category scalar type (float, double, half, bfloat16).  > Resolves def-type aliases via *crisp-type-aliases* first, then checks  > *crisp-types* directly (for primitives like 'float), then falls back  > to compute-base-type for derived types.


---
### DEFUN `%CRISP-RECORD-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC names a def-record (category :record).  >    Handles parameterized forms like (V-POINT :EARNESTNESS 3.0).


---
### DEFUN `%GET-RECORD-RUNTIME-FIELDS`
- **Args**: `(REC-TYPE-SPEC)`

  > Returns a list of (FIELD-NAME RESOLVED-FIELD-TYPE) for the runtime  >    (non-:c-t) members of the record type named by REC-TYPE-SPEC.  >    Handles parameterised forms like (V-POINT :EARNESTNESS 3.0).


---
### DEFUN `%RECORD-ACCESSOR-SYSTEM-GENERATED-P`
- **Args**: `(ACCESSOR-SYM REC-TYPE)`

  > Returns T if ACCESSOR-SYM (e.g. X~) is the single system-generated  >    accessor for REC-TYPE — i.e. it has NOT been user-overloaded.  >    Heuristic: count *function-table* entries whose first parameter type  >    matches REC-TYPE.  Exactly 1 means system-generated only.


---
### DEFUN `%RECORD-FIELD-PARAM-SYM`
- **Args**: `(PARAM-SYM FIELD-NAME PKG)`

  > Creates the exploded scalar symbol for PARAM-SYM's FIELD-NAME.  >    E.g. VP + X -> VP_X.


---
### DEFUN `%SUBSTITUTE-RECORD-ACCESSORS`
- **Args**: `(FORM RECORD-SUBS-HT RECORD-TYPE-HT)`

  > Recursively walks FORM (a raw Crisp body S-expression) and substitutes:  >      (~field~ p)  -> p_field   (always, ~field~ is non-overloadable)  >      (field~  p)  -> p_field   (only when field~ is system-generated for p's type)  >    RECORD-SUBS-HT maps param-sym -> alist of (field-sym . exploded-sym).  >    RECORD-TYPE-HT  maps param-sym -> rec-type-spec.


---
### DEFUN `%FIX-RECORD-GRAD-CELL-EMISSIONS`
- **Args**: `(FORM GRAD-CELL-SYMS)`

  > Post-processes the backward-walk output.  >    For any (SET! var expr) where VAR is in GRAD-CELL-SYMS,  >    rewrites to (SET! (~ var) expr), since the gradient output  >    for a record field is a cell, not a plain scalar.  >    GRAD-CELL-SYMS is a list of symbols that need cell-style emission.


---
### DEFUN `%EXPAND-RECORD-KERNEL-INPUTS`
- **Args**: `(INPUTS INPUT-TYPES PKG)`

  > Recursively expands record-typed inputs into their scalar fields,  >    chasing through nested records.  Also handles struct kernel inputs  >    per the Shadow Struct design: structs are NOT exploded; instead a  >    single shadow-grad-cell is paired with each struct param.  >   >    Returns 9 values: (flat-inputs flat-input-types reassembly-bindings  >    grad-out-params grad-out-types record-subs-ht record-type-ht  >    grad-cell-syms struct-shadow-info).  >   >    The 9th value, struct-shadow-info, is an alist:  >      ((STRUCT-PARAM-SYM SHADOW-GRAD-SYM SHADOW-TYPE FIELD-ADJ-ALIST) ...)  >    used by %fix-struct-shadow-writes to emit the final shadow-write.  >   >    Leaf scalar fields (float or integer) produce grad cells per 101.  >    Nested-record fields produce a synthetic intermediate sym that gets  >    registered in record-subs-ht/record-type-ht so the substitution  >    machinery walks through it; their leaf fields are further exploded.


---
### DEFUN `%BACKWARD-SKIP-FN-P`
- **Args**: `(FN-SYM)`

  > Returns T if FN-SYM should be silently skipped in the AD backward walk.  >   >    Endeavor 145 P1: INNER-DIMENSION / OUTER-DIMENSIONS are gradient-inert shape queries.  >    Endeavor 145 P3b: MAKE-REGISTER-TILE is an ALLOCATOR, gradient-inert like the  >    make-scratch-* constructors above it — its paired adjoint tile is created by  >    %mma-ad-adj-init, not by the walk.  >   >    Endeavor 138 rings: the SCRATCH-RING constructors are allocators exactly as their non-ring  >    forms are (a ring is rank+1 scratch), and their paired adjoint rings likewise come from  >    %augment-scratch-adj-bindings.  The BARRIER ring is inert for a different reason: a barrier  >    carries no value, only ordering.  Without these, 138/03 and 138/06 failed with  >   >        Function MAKE-ASYNC-BARRIER-RING is not differentiable.  Wrap the kernel in  >        'forward-only' if differentiation is not needed...  >   >    which points away from the fix — the kernel IS differentiable; a scheduling object simply has  >    no gradient.  MAKE-ASYNC-BARRIER is listed alongside it: the plain barrier only avoided this  >    by never reaching the walk as a call, which is luck rather than design.  >   >    Endeavor 146 Gap 2: MOD is GONE from this list, and REM never joined it.  138 put MOD here  >    as "INDEX arithmetic" with a caveat admitting the treatment was wrong for floats — a float  >    mod has derivative 1 almost everywhere, so a mod in a value position got a silent ZERO.  >    Both now have real rules in %handle-math-and-trig-backward instead.  >   >    The general point, since this list attracts shortcuts: an entry here is a claim about an  >    OPERATOR, namely that it produces no value a gradient could flow through.  That is true of  >    allocators, barriers and shape queries — genuine non-values.  It was never true of rem/mod.  >    What actually made `(mod grid-k 2)` contribute nothing is that its OPERAND is inactive, and  >    %active-scalar-vars already determines that on its own without anyone declaring anything.


---
### DEFUN `%COLLECT-RECORD-PARAM-INFO`
- **Args**: `(ENV PKG)`

  > Record/struct params + their field info, in declaration order.


---
### DEFUN `%COLLECT-ALL-DIFF-PARAM-SYMS-FOR-RETURN`
- **Args**: `(ENV RECORD-PARAM-INFO &OPTIONAL ACTIVE-SET)`

  > Full ordered list of 'differentiable param syms' used for emitting the multi-value  >    return. ACTIVE-SET (A2) gates integer scalar params: an int is included only when  >    active (differentiably reaches the return).


---
### DEFUN `%BUILD-RECORD-PARAM-FIELD-ADJS-HT`
- **Args**: `(RECORD-PARAM-INFO)`

  > Build the hash table record-param-field-adjs-ht.


---
### DEFUN `%COLLECT-TENSOR-PARAM-INFO`
- **Args**: `(ENV PKG)`

  > Handle params (tensors + cells + -- endeavour 223 -- soa-vectors) + their grad-out info, in  >    declaration order.  A soa-vector's grad-out is (soa-vector S_ADJ ..).


---
### DEFUN `%REGISTER-HOF-DIFFERENTIABLE-FUNCTION`
- **Args**: `(NAME ENV FLOAT-PARAM-SYMS FN-PARAM-ENTRIES N-RETURN BODY-FORMS)`

  > Register the HOF details for autodiff compilation.


---
### DEFUN `%GENERATE-BACKWARD-COMPANION-AST-BODY`
- **Args**: `(NAME PARAMS ENV DECLARATIONS BODY-FORMS PKG N-FLOAT-PARAMS
              N-RETURN RETURN-TYPES-NON-VOID RECORD-PARAM-INFO
              RECORD-PARAM-FIELD-ADJS-HT ALL-DIFF-PARAM-SYMS-FOR-RETURN)`

  > Generate backward companion def-function AST body.


---
### DEFUN `%GENERATE-BACKWARD-FUNCTION-AST`
- **Args**: `(NAME PARAMS DECLARATIONS BODY-FORMS)`

  > Generates the backward companion (def-function NAME_GRAD ...) for a differentiable user  >    function.  >   >    BUG 038: additionally RETAINS the callee's parameter symbols and body in  >    *differentiable-hof-store*, so the backward walk can inline it at a call site instead of  >    calling a companion.  Stored for every differentiable def-function, not just HOFs, and stored  >    BEFORE the gradient-inert early return — a function can be inline-differentiable even when it  >    has no companion, which is exactly the 137/04 case.  Reusing the HOF store rather than adding  >    a global keeps it on the existing initialize-compiler clrhash, so a body cannot leak between  >    two specs compiled in the same image (run-specs runs in-process).  The HOF reader is not  >    disturbed: it is only reached when *differentiable-functions* says :hof t.


---
### DEFUN `%GENERATE-BACKWARD-FUNCTION-WALK`
- **Args**: `(FLAT-ANF FLOAT-PARAM-SYMS T-GRAD-SYMS RETURN-VARS &OPTIONAL
              TENSOR-INPUTS-HT ANY-DOUBLE RETURN-ADJ-TYPES)`

  > Generates the backward-pass body for a def-function.  > FLAT-ANF         : flattened ANF of the forward function body.  > FLOAT-PARAM-SYMS : parameter symbols whose types are float (get delta outputs).  > T-GRAD-SYMS      : symbols for the incoming gradient inputs (one per return value).  > RETURN-VARS      : symbols of the return variables (identified from FLAT-ANF last element).  >   > 101 extension: TENSOR-INPUTS-HT (optional hash-table mapping each tensor-sub-  > fn-param symbol to its tensor type) is threaded into %handle-single-value-  > backward so tensor reads inside the body emit atomic-add into the corresponding  > &out grad-tensor.  >   > Returns a (let (...) ...) form suitable as the body of the _GRAD companion function.


---
### DEFUN `%CHECK-FN-BODY-FOR-MUTATIONS`
- **Args**: `(BODY-FORMS PARAM-NAMES FN-NAME)`

  > Walks BODY-FORMS looking for (set! (~ p) ...) where p is in PARAM-NAMES.  > Signals a compiler error if any mutation is detected, naming FN-NAME.


---
### DEFUN `%CRISP-FUNCTION-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC is a parsed :function-type or :function-literal specifier.


---
### DEFUN `%SUBST-FORM`
- **Args**: `(FORM SUBST-ALIST)`

  > Recursively substitute atoms in FORM according to SUBST-ALIST (list of (sym . replacement)).


---
### DEFUN `%REMOVE-FUNCALL`
- **Args**: `(FORM FN-PARAM-SYM CONCRETE-FN-SYM)`

  > Recursively replace (funcall FN-PARAM-SYM ...) or (funcall (function X) ...)  > with (CONCRETE-FN-SYM ...) in FORM.


---
### DEFUN `%FN-NAME-IS-GRAD-P`
- **Args**: `(NAME)`

  > Returns T if NAME ends with the _GRAD suffix, indicating it is already  > a backward companion and should not receive its own companion.


---
### DEFUN `%EXTRACT-RETURN-VARS`
- **Args**: `(FLAT-ANF)`

  > Returns the list of return-value symbols from FLAT-ANF.  > Handles both implicit last-expression and explicit (return v0 v1 ...) forms.


---
### DEFUN `%CRISP-INTEGER-TENSOR-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC resolves to a tensor whose element type is an integer  > category (:signed-int or :unsigned-int). Mirrors %crisp-float-tensor-type-p.


---
### DEFUN `%INTEGER-TENSOR-ELEM-TO-FLOAT`
- **Args**: `(TYPE-SPEC)`

  > Replaces the element type of an integer tensor with its float analog:  >    64-bit integers (long, ulong) → double; all others → float.  >    Returns TYPE-SPEC unchanged if it is not an integer tensor.


---
### DEFUN `%CRISP-INTEGER-SCALAR-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC (possibly a type alias) resolves to an integer  > scalar type (signed or unsigned).  Mirrors %crisp-float-type-p but for ints.


---
### DEFUN `%INTEGER-SCALAR-TO-FLOAT-SCALAR`
- **Args**: `(TYPE-SPEC)`

  > Returns the float-analog scalar type for an integer scalar:  >    64-bit (long, ulong) → double; smaller ints → float.  Type aliases are  >    resolved.  Returns TYPE-SPEC unchanged if it is not an integer scalar.


---
### DEFUN `%CRISP-INTEGER-CELL-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC is a cell whose element type is an integer scalar.


---
### DEFUN `%INTEGER-CELL-ELEM-TO-FLOAT`
- **Args**: `(TYPE-SPEC)`

  > Replaces the element type of an integer cell with its float analog.  >    Returns the keyword form (cell float-elem :address-space addr) — length 4 —  >    to satisfy downstream consumers like marshall-cell that reject the canonical  >    3-tuple positional form.  Returns TYPE-SPEC unchanged if it is not an  >    integer cell.


---
### DEFUN `%AD-ENUM-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC (after alias resolution) names a def-enumeration, or is a keyword  >    literal's singleton type (keyword :k).  ADV-007.


---
### DEFUN `%223-SOA-VECTOR-ADJOINT-TYPE`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 223 (E1): the adjoint type of a soa-vector -- the SAME view over the 101 shadow  >    struct.  (soa-vector S addr align) -> (soa-vector S_ADJ addr align).  S_ADJ promotes int  >    members to float (as an integer tensor's gradient is a float tensor), and is minted for every  >    def-struct under --differentiate (%inject-shadow-struct-forms).  The view geometry (start,  >    length, pitch, stride) is in ELEMENTS, so it carries over unchanged.  Returns NIL when  >    TYPE-SPEC is not a soa-vector.  >    Endeavour 224: S may be a template instance list, (complex float); its shadow is named from  >    the instance symbol, COMPLEX_FLOAT -> COMPLEX_FLOAT_ADJ (%224-struct-instance-symbol).


---
### DEFUN `%PROMOTE-TO-FLOAT-ADJOINT`
- **Args**: `(TYPE-SPEC)`

  > Generalised float-adjoint type promotion for AD output gradient slots.  >    - integer scalar      → float / double scalar  >    - enum scalar         → float (an enum is an i32; ADV-007)  >    - integer tensor      → float / double tensor (element-type promoted)  >    - integer cell        → cell of float / double  >    - soa-vector of S     → soa-vector of S_ADJ, same addr / align (endeavour 223, E1)  >    - vector of S (AoS)   → vector of S_ADJ, same shape (endeavour 224)  >    - everything else     → unchanged (already float, or non-numeric)  >    Used to produce caller-supplied _GRAD seed types and input _GRAD output  >    types that mirror the input shape with float adjoint values.


---
### DEFUN `%AD-PROMOTES-TO-DOUBLE-P`
- **Args**: `(TYPE-SPEC)`

  > T if the ADJOINT of a value of TYPE-SPEC is DOUBLE (double / long / ulong, or a  >    cell/tensor thereof). Canonicalizes first, because %promote-to-float-adjoint  >    leaves a non-integer type ALIAS unresolved (e.g. a (cell double) alias).


---
### DEFUN `%AD-ZERO`
- **Args**: `(DOUBLE-P)`

  > The typed zero literal for a fresh adjoint accumulator: (as double 0.0) when  >    DOUBLE-P, else 0.0.


---
### DEFUN `%AD-SCALAR-ADJOINT-TYPE`
- **Args**: `(TYPE-SPEC)`

  > The SCALAR adjoint type ('float or 'double) for a scalar value of TYPE-SPEC.


---
### DEFVAR `*AD-ANY-OUTPUT-DOUBLE*`

  > Dynamically bound (by the kernel walk and the sub-function walk) to T when the  >    backward chain runs in double — any output/param/return promotes to double. Read  >    by the value-if/let and FFI paths so their fresh adjoints get the typed zero  >    (%ad-zero) too, without threading the flag through every call.


---
### DEFVAR `*RECORD-PARAM-FIELD-ADJS*`

  > Hash table: record-sym -> alist of (FIELD-NAME-STR . FIELD-ADJ-SYM)  >    in declaration order.  Bound during backward walk for sub-functions  >    with record params, and for kernels with record-valued ANF temps  >    (constructed via make-RECORD).  Otherwise NIL.  >   >    Consumers:  >      - The accessor rule in %handle-single-value-backward routes adjoint  >        flow from (FIELD~ p) to the per-field synth adj.  >      - The %construct-struct case flows per-field adjs to constructor args.  >      - %emit-sub-fn-backward distributes deltas per-field when an arg is  >        a record-valued symbol.


---
### DEFVAR `*STRUCT-KERNEL-PARAM-SHADOWS*`

  > Hash table: struct-kernel-param-sym -> (cons SHADOW-GRAD-SYM FIELD-ADJ-ALIST).  >    FIELD-ADJ-ALIST is an alist of (FIELD-NAME-STR . FIELD-ADJ-SYM) in  >    declaration order.  Bound by %generate-backward-kernel-ast around  >    the backward walk when struct kernel params are present.  Used by:  >      - The accessor rule in %handle-single-value-backward.  >      - The shadow-write postprocessor.


---
### DEFUN `%SCAN-FORMS-FOR-RECORD-INFO`
- **Args**: `(FORMS)`

  > Walks FORMS (recursing through progn / with-template-type) and returns  >    an alist mapping (symbol-name TYPE-NAME) -> count of non-:c-t,  >    non-brand runtime fields. Used during pre-registration when *crisp-types*  >    isn't yet populated.  >   >    Includes BOTH def-record AND def-struct (records and structs at the  >    sub-function AD level both contribute their field count toward the  >    differentiability gate).  Also includes derived-from-{record,struct}  >    types: when (def-derived-type NEW BASE ...) is encountered and BASE is  >    already in the alist, NEW is added with the same field count.  >   >    The name `record-info` is historical; the alist now tracks structs too.


---
### DEFUN `%RESOLVE-TO-BASE-TYPE-FOR-STRUCTS-OR-RECORDS`
- **Args**: `(PD-TYPE)`

  > If PD-TYPE names a derived type whose base is a struct OR a record,  >    returns the base type symbol.  Otherwise returns PD-TYPE unchanged.  >    Used by sub-function gate widening to accept derived-from-struct types  >    in addition to derived-from-record types.


---
### DEFUN `%COUNT-DIFFERENTIABLE-CONTRIBUTIONS`
- **Args**: `(PD-TYPE &OPTIONAL RECORD-INFO)`

  > Returns the number of SCALAR-DELTA contributions this parameter type  >    makes at the SUB-FUNCTION level (def-function).  Used to size the  >    multi-value-return arity at the sub-fn _GRAD boundary.  >   >    - Records / derived-from-records  -> runtime-field count (per-field deltas).  >    - Structs  / derived-from-structs -> runtime-field count (same convention).  >    - Float scalars                   -> 1.  >    - Tensors, cells, integer scalars -> 0.  These contribute zero scalar  >      deltas; tensors flow grad via &out grad-tensor params instead  >      (see %has-tensor-diff-param-p and the tensor-sub-fn pipeline).  >   >    RECORD-INFO (optional alist of (NAME-STR . FIELD-COUNT)) bridges the  >    pre-registration ordering issue where *crisp-types* isn't yet  >    populated. When supplied, it takes priority over the runtime registry.


---
### DEFUN `%ASV-UNION`
- **Args**: `(EXPRS ENV)`

  > Union of %active-scalar-vars over EXPRS.


---
### DEFUN `%ACTIVE-SCALAR-VARS`
- **Args**: `(EXPR ENV)`

  > Set (list) of scalar symbols that DIFFERENTIABLY affect EXPR's value. ENV is an  >    alist mapping a let-bound symbol to its own active-scalar-var set.  >    Endeavour 223: an indexed accessor (m~ obj i ..) propagates nothing, as ~ does.


---
### DEFUN `%ACTIVE-SCALAR-PARAM-SET`
- **Args**: `(PARAMS BODY-FORMS)`

  > Subset of PARAMS (symbols) that are ACTIVE — differentiably affect the value of  >    BODY-FORMS' final form (the function's return).


---
### DEFUN `%COUNT-ACTIVE-CONTRIBUTIONS`
- **Args**: `(PD-TYPE SYM ACTIVE-SET &OPTIONAL RECORD-INFO)`

  > Like %count-differentiable-contributions, but an INTEGER scalar param counts 1  >    only when SYM is in ACTIVE-SET (A2 activity analysis). Float / tensor / cell /  >    record behavior is unchanged — this only ADDS active-int contributions.


---
### DEFUN `%CRISP-TENSOR-PARAM-TYPE-P`
- **Args**: `(PD-TYPE)`

  > Returns T if PD-TYPE is a tensor (float-element or integer-element) at the sub-function  >    level.  Used to decide whether a sub-fn param contributes a tensor grad-out (vs a scalar  >    delta).  >   >    Handles four forms:  >    - List form: (tensor float 1 ...) — caught by the existing helpers.  >    - Mangled-template-name symbol: TENSOR_FLOAT_1_GLOBAL_COMPACT_LAST — produced by Crisp's  >      template instantiation.  Detected by name prefix.  >    - Plain symbol naming a registered tensor type.  >    - BUG 038: a user `def-type` ALIAS of a tensor/vector/matrix type.  The docstring always  >      claimed the third case was handled, but nothing resolved aliases, so  >   >          (def-type mat-t (matrix float ...))  >          (def-function stage (src tile) (declare #'(mat-t tile-t => ulong)) ...)  >   >      looked like a function with NO differentiable parameters at all.  %generate-backward-  >      function-ast then took its `(zerop n-float-params)` early return, which does not merely skip  >      the companion — it marks the function gradient-INERT, so calls to it are skipped in the  >      backward walk deliberately and silently, as a documented zero.  Aliasing a parameter type is  >      not a semantic change, so it must not be an AD-visible one.  %is-tensor-alias already  >      existed for precisely this question.


---
### DEFUN `%CRISP-CELL-PARAM-TYPE-P`
- **Args**: `(PD-TYPE)`

  > Returns T if PD-TYPE is a cell of a SCALAR element type (float or  >    integer) at the sub-function level.  Cells flow grad via &out  >    grad-cell, same pattern as tensors.  >   >    Cells of structs/records are NOT accepted here — their grad-cell  >    would need to be a cell of the corresponding shadow type, and the  >    chain rule for `(set! (field~ (~ c)) ...)` is structurally different  >    (deferred).  >   >    Recognizes three forms (mirrors %crisp-tensor-param-type-p):  >    - List form: (cell float :address-space :global ...).  >    - Mangled template name like CELL_FLOAT_GLOBAL — produced by Crisp's  >      template instantiation.  Detected by name prefix + scalar element.  >    - Plain symbol naming a registered cell type.


---
### DEFUN `%CRISP-HANDLE-PARAM-TYPE-P`
- **Args**: `(PD-TYPE)`

  > Returns T for any sub-fn param type that flows grad via &out grad-handle:  >    tensors AND cells.  Both go through the same convention — paired with  >    an &out grad-handle of matching shape, body atomic-adds into it.  >    Endeavour 223: soa-vectors too.  222 registers a soa-vector as a def-RECORD (its 7 ABI slots),  >    so without this a soa param of a def-function was SROA'd into six scalar adjoints and its member  >    reads had no rule; as a handle it pairs with an &out (soa-vector S_ADJ ..) like a tensor.


---
### DEFUN `%HAS-TENSOR-DIFF-PARAM-P`
- **Args**: `(ENV)`

  > Returns T if ENV contains at least one non-&OUT parameter that flows  >    grad via a paired &out grad-handle (tensor OR cell).  Used by the  >    sub-function pre-reg + _GRAD generator gates: a sub-fn with such  >    params is differentiable even when its scalar-delta count is zero.  >   >    Name is historical (originally tensor-only); now covers cells too.


---
### DEFUN `%TRIVIAL-ACCESSOR-BODY-P`
- **Args**: `(BODY-FORMS)`

  > Returns T if BODY-FORMS is a single (return (%extract-struct-member obj idx))  >    — i.e. a trivial field-extraction accessor.  Used to detect auto-generated  >    accessors that def-derived-type emits without a `(crisp-system-generated)`  >    declaration (def-record's accessors ARE marked, but def-derived-type's are  >    not).  These accessors don't need their own _GRAD: the kernel-side accessor  >    rule handles them inline.


---
### DEFUN `%ADJ-TYPE-FOR-FIELD`
- **Args**: `(FORWARD-TYPE &OPTIONAL STRUCT-NAME-SET)`

  > Returns the adjoint type for a forward struct field's TYPE, per  >    the 101 promotion rules.  >   >    - half / bfloat16      -> float (endeavour 163: 16-bit values, 32-bit gradients; BUG 191)  >    - other float scalar   -> same  >    - integer scalar       -> float (or double for long/ulong)  >    - branded primitive    -> base type, then promote (same rules)  >    - nested struct        -> <INNER>_ADJ  >   >    STRUCT-NAME-SET (optional hash table, symbol->T) covers struct types  >    that will be defined by upcoming def-struct forms in the same  >    compilation unit but haven't been registered in *crisp-types* yet.  >    At shadow-injection time (before any macro expansion), this is the  >    only way to know which symbols are struct types.


---
### DEFUN `%GENERATE-SHADOW-DEF-STRUCT-FORM`
- **Args**: `(DEF-STRUCT-FORM &OPTIONAL STRUCT-NAME-SET)`

  > Given (def-struct NAME (f0 t0) (f1 t1) ... brand-decls...), returns  >    the matching (def-struct NAME_ADJ (f0 adj_t0) (f1 adj_t1) ...) form.  >    Brand declarations are dropped.  :c-t members are preserved (their  >    value is a forward-time constant; not differentiable but harmless).  >    STRUCT-NAME-SET enables recognizing nested struct field types whose  >    def-struct forms appear elsewhere in the compilation unit.


---
### DEFUN `%COLLECT-STRUCT-NAMES-FROM-FORMS`
- **Args**: `(FORMS)`

  > Walks FORMS at the top level and returns a hash table mapping each  >    (def-struct NAME ...) NAME (and only structs, not records) to T.  >    Used by shadow-injection to recognize struct field types when  >    *crisp-types* isn't yet populated.


---
### DEFUN `%INJECT-SHADOW-STRUCT-FORMS`
- **Args**: `(FORMS)`

  > Walks FORMS at the top level.  After each (def-struct NAME ...) that  >    defines a NON-shadow struct, appends (def-struct NAME_ADJ ...).  >    Already-shadow structs (name ends with _ADJ) are passed through.  >    def-record forms are left untouched (records SROA, no shadow needed).  >    Other forms unchanged.  >   >    First pass collects all struct names so the shadow generator can  >    recognize nested struct field types.


---
### DEFUN `%CRISP-STRUCT-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC names a registered def-struct (category :struct).  >    Distinct from %crisp-record-type-p (which checks category :record).  >    Endeavour 224: a template instance list, e.g. (complex float), is checked as its instance  >    (COMPLEX_FLOAT); before, the head COMPLEX -- the template, not a type -- was looked up.


---
### DEFUN `%SHADOW-TYPE-NAME-FOR`
- **Args**: `(STRUCT-TYPE-NAME)`

  > Returns the shadow struct's type symbol for STRUCT-TYPE-NAME.


---
### DEFUN `%MAKE-SHADOW-CONSTRUCTOR-NAME-FOR`
- **Args**: `(STRUCT-TYPE-NAME)`

  > Returns the MAKE-<TYPE>_ADJ constructor symbol for STRUCT-TYPE-NAME.


---
### DEFUN `%NESTED-FIELD-INFO-P`
- **Args**: `(FIELD-INFO)`

  > T if FIELD-INFO from a struct-shadow alist refers to a nested struct  >    (an alist), as opposed to a scalar leaf (a symbol).


---
### DEFUN `%REGISTER-SHADOW-ANF-INTERMEDIATES`
- **Args**: `(FLAT-ANF SHADOW-HT)`

  > Pre-scans FLAT-ANF for bindings of the shape (TEMP (FIELD~ SHADOW-TRACKED-SYM))  >    where SHADOW-TRACKED-SYM is in SHADOW-HT and the field's info is a  >    nested-struct alist.  Registers TEMP in SHADOW-HT (with the nested  >    alist as TEMP's field-adj-alist) so subsequent accessor calls on TEMP  >    can route deeper.  Mutates SHADOW-HT in place.  >   >    Must run BEFORE the backward walk so the accessor case can consult  >    the augmented map.


---
### DEFUN `%BUILD-STRUCT-FIELD-ADJ-ALIST`
- **Args**: `(PARAM-SYM STRUCT-TYPE PKG)`

  > Recursively builds a field-adj-alist for a struct kernel param of  >    STRUCT-TYPE.  Each entry is (FIELD-NAME-STR . FIELD-INFO) where:  >   >    - For scalar fields: FIELD-INFO is the per-field adj symbol  >      (e.g. r_top-left_x_adj).  >    - For nested struct fields: FIELD-INFO is itself an alist of the  >      same shape, recursively descended.  >   >    PARAM-SYM is the prefix used when generating leaf adj sym names  >    (so leaves nested under r.top-left get names like r_top-left_x_adj).


---
### DEFUN `%BUILD-SHADOW-CTOR-FORM`
- **Args**: `(STRUCT-TYPE-NAME FIELD-ADJ-ALIST PKG)`

  > Builds a (MAKE-<S>_ADJ :field1 val1 :field2 val2 ...) form recursively.  >    For scalar leaf fields, val is wrapped in (%volatile-read SYM) — see  >    IGC SROA-aliasing workaround commentary above.


---
### DEFUN `%COLLECT-ALL-LEAF-ADJ-SYMS`
- **Args**: `(FIELD-ADJ-ALIST)`

  > Collects all leaf adj syms (scalars at the bottom of a nested alist)  >    recursively.


---
### DEFUN `%ENSURE-LEAF-ADJ-BINDINGS`
- **Args**: `(FORM LEAF-ADJ-SYMS)`

  > If FORM is `(let (bindings) body...)`, augments the bindings list with  >    `(sym 0.0)` for each sym in LEAF-ADJ-SYMS not already bound.  Used to  >    ensure that leaf adj syms referenced ONLY by the shadow-write  >    postprocessor (i.e. unused in the kernel body) have valid zero-init  >    bindings.


---
### DEFUN `%FIX-STRUCT-SHADOW-WRITES`
- **Args**: `(FORM STRUCT-SHADOW-INFO)`

  > Postprocesses the kernel backward walk's output.  For each struct  >    kernel input S in STRUCT-SHADOW-INFO, replaces the default scalar  >    input-grad-write `(set! S_GRAD S_ADJ)` with the correct shadow-  >    struct write `(set! (~ S_GRAD) (MAKE-<S>_ADJ ...))` — building  >    the shadow constructor recursively for nested struct fields.  >   >    STRUCT-SHADOW-INFO is the alist returned as the 9th value of  >    %expand-record-kernel-inputs:  >      ((STRUCT-PARAM-SYM SHADOW-GRAD-SYM SHADOW-TYPE FIELD-ADJ-ALIST) ...)  >   >    Other (set! ...) forms are passed through unchanged.


---
### DEFUN `%BACKWARD-SKIP-FN-P-145P1-BASE`
- **Args**: `(FN-SYM)`

  > Returns T if FN-SYM should be silently skipped in the AD backward walk.  >   >    Endeavor 145 P1: INNER-DIMENSION / OUTER-DIMENSIONS join the gradient-inert shape  >    queries.  Both are pure reads of a tensor's extents — `(inner-dimension A B)` is K,  >    `(outer-dimensions A B)` is (values M N) — so they carry no value dependence and  >    contribute exactly zero gradient, like EXTENTS~ / STRIDES~ / NUM-ROWS above them.  >    Their forward values remain available to the backward via the primal replay in  >    %generate-backward-kernel-ast.


---
### DEFUN `%BACKWARD-SKIP-FN-P-145P1`
- **Args**: `(FN-SYM)`

  > the 173 warp builtins join the gradient-inert coordinate queries.


---
### DEFUN `%MMA-AD-PRELOWER-MMTS`
- **Args**: `(FORM)`

  > Endeavor 145 P8: pre-lower matrix-multiply-tile-stride ahead of the AD pre-pass.  >    When FORM is a LET, its bindings supply the register-tile dims map first.


---
### DEFUN `%MMA-AD-WALK-FORMS`
- **Args**: `(TREE FN)`

  > Endeavor 145 P3b: apply FN to every cons subform of TREE, outermost first.  >   >    The tile maps below MUST see the whole tree, not just the top level of flat-anf.  >    `flatten-anf-body` flattens LET and PROGN but leaves a DOTIMES / IF / WHEN body NESTED —  >    so in a K-looped matmul (the realistic shape) the load-tile-at forms live inside the loop  >    and a top-level-only scan finds nothing.


---
### DEFUN `%MMA-AD-TILE-SOURCE-MAP`
- **Args**: `(FLAT-ANF)`

  > Endeavor 145 P3b: alist TILE-SYM -> (GLOBAL-SRC ORIGIN-FORMS) for every  >    `(load-tile-at SRC TILE (ORIGIN...))` anywhere in FLAT-ANF.  >   >    This is what lets the backward stage a TRANSPOSED operand without reconstructing the  >    forward's staging: it reads the original global matrix at the same origin.  The origin  >    forms are carried through verbatim, so a loop-dependent origin like (* kt 16) still  >    resolves against the backward's own loop variable.


---
### DEFUN `%MMA-AD-TRANSPOSED-STAGE`
- **Args**: `(DST SRC ORIGIN ROWS COLS)`

  > Endeavor 145 P3b: a workgroup-collective TRANSPOSING copy of the ROWS x COLS block of SRC  >    at ORIGIN into DST (which is COLS x ROWS).  >   >    Plain element moves via workgroup-stride — the same collective the scratch `fill-tile`  >    uses — so it costs no MMA and needs no ColumnMajor support.  Emitted as source, so it  >    lowers through the ordinary analyzer path on both backends.


---
### DEFUN `%MMA-VIA-TILE-BACKWARD`
- **Args**: `(FORM DIMS-MAP SRC-MAP INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG
              &OPTIONAL A-SRC-IN AOY-IN AOX-IN B-SRC-IN BOY-IN BOX-IN)`

  > Endeavor 145 P3b: the backward for  >    `(mma-accumulate-via-tile (M N K) C-TILE A-TILE B-TILE ...)`.  >   >    Emits ONE nested LET holding the backward's temporaries and the two backward GEMMs:  >   >        dC-slm (Mt x Nt) <- store-tile C-tile_ADJ      ; register accumulator -> SLM  >        AT-slm (Kt x Mt) <- transposed stage of A's global source  >        BT-slm (Nt x Kt) <- transposed stage of B's global source  >          dA-reg (Mt x Kt) : mma-accumulate-via-tile  dA-reg  dC-slm  BT-slm  >          dB-reg (Kt x Nt) : mma-accumulate-via-tile  dB-reg  AT-slm  dC-slm  >        store-tile dA-reg -> A-tile_ADJ ;  store-tile dB-reg -> B-tile_ADJ  >   >    From there the existing endeavor-111 machinery finishes the job: A-tile_ADJ / B-tile_ADJ  >    are already auto-allocated, and %load-tile-at-bwd already scatters them into A_GRAD /  >    B_GRAD.  Because the walk runs in reverse, this rule's emission lands BEFORE those  >    scatters in the generated backward — which is the order the chain rule needs.  >   >    ERRORS when a shape or a staging source is not compile-time recoverable.  It used to  >    return NIL and let the caller fall through — but the walk's fallthrough DROPS the form,  >    which hands back a silent ZERO gradient.  That is the same silent-wrong-answer class as  >    the K-step bug P3a fixed, and it actually bit: a K-LOOPED matmul emitted a backward with  >    no MMA in it at all, because the maps only scanned the top level of flat-anf and the  >    loop body is nested.  Better to refuse to compile than to quietly return zeros.  >   >    Endeavour 163 defect C (BUG 054): the three STAGED tiles are MMA OPERANDS, so they take the  >    forward operand's ELEMENT TYPE, not a hardcoded FLOAT.  The two register accumulators stay  >    FLOAT, which is correct mixed precision -- XMX and the tensor cores take 16-bit operands and  >    accumulate in fp32.  When the operand element IS float the emission is byte-for-byte what it  >    was, so every tf32 kernel is unaffected.


---
### DEFUN `%MMA-VIA-TILE-BACKWARD-LOGGED`
- **Args**: `(FORM DIMS-MAP SRC-MAP INPUTS OUTPUTS LOCAL-ADJ-FN KERNEL-PKG)`

  > Endeavor 145 P3b: %mma-via-tile-backward plus a log of the emitted backward AST.  >    The tile-level backward is the most intricate emission in the AD engine, and it is  >    assembled from source forms that then go through the ordinary analyzer + SROA explosion —  >    so seeing the pre-analysis AST is the single most useful debugging artifact when a  >    backward fails to compile.  Run the compiler with --log-level=debug to see it.


---
### DEFUN `%MMA-AD-REGISTER-OPERAND-TILE-P`
- **Args**: `(INIT-FORM)`

  > T when INIT-FORM is a make-register-tile carrying an :operand key — i.e. an MMA  >    A/B operand tile (endeavor 142's register-resident load-tile overload) rather than  >    an accumulator.  >   >    Scans by symbol-name rather than comparing to a keyword object: the form is read in  >    the kernel's package, and this stays correct if :operand ever arrives as a non-keyword  >    symbol.  The scan starts past the dims/init positions so a literal init value can  >    never be mistaken for the key.


---
### DEFUN `%AD-ADJ-ELEM`
- **Args**: `(FORWARD-ELEM CL-PKG)`

  > The element type for an adjoint of a value whose forward element type is FORWARD-ELEM:  >    the WIDER of FORWARD-ELEM and FLOAT.  >   >    Endeavour 165.  half / bfloat16 promote to FLOAT -- deliberate, and endeavour 163 path (a)  >    depends on it (16-bit weights, 32-bit gradients).  DOUBLE stays DOUBLE, because FLOAT there  >    would be a downgrade that silently halves the precision of a gradient.  Anything unrecognised  >    keeps FLOAT, the pre-165 answer.


---
### DEFUN `%AD-ADJ-ZERO`
- **Args**: `(FORWARD-ELEM CL-PKG)`

  > The zero literal matching %ad-adj-elem's answer.  A bare 0.0 reads as FLOAT and will not  >    match a double fragment field; `d` is Crisp's double literal suffix (docs/ideal_001.md).


---
### DEFUN `%MMA-AD-ADJ-INIT`
- **Args**: `(INIT-FORM)`

  > Endeavor 145 P3b: the adjoint allocator paired with a forward tile binding.  >   >    Scratch tiles keep the existing behaviour (%promote-scratch-init-for-ad, which also  >    promotes e.g. ulong -> double).  >   >    Endeavor 146 Gap 4: a register tile's adjoint depends on WHICH ROLE the tile plays.  >   >      ACCUMULATOR  (no :operand)  -> a same-shaped register tile zeroed to 0.0.  >         The C adjoint is filled by %load-register-tile-acc from C_GRAD and then staged  >         to SLM by the VJP itself, so registers are right for it.  >   >      OPERAND      (:operand :a/:b) -> a same-shaped SCRATCH MATRIX.  >         EVERY consumer of an operand adjoint indexes it as memory: the scalar lowering  >         writes it with workgroup-stride + ~, the MMA fast path uses it as a store-tile  >         DESTINATION, and %load-tile-at-bwd reads it element-wise to scatter into the  >         global gradient.  A register tile cannot be written element-wise at all —  >         %explode-register-tiles has replaced the whole-tile symbol with per-lane  >         fragment vars by then, so `(~ TILE m k)` has no TILE to resolve.  This is not  >         an AD-specific fact: the same write fails in a forward-only kernel.  >   >    145 never hit this because its specs staged operands through make-scratch-matrix +  >    load-tile-at, so operand adjoints were ALREADY scratch.  142 Phase A introduced  >    register-resident operands via the load-tile overload, and this allocator had never  >    learned about them.  >   >    NOT a new derivative: dA = dC.B^T and dB = A^T.dC are unchanged and both lowerings  >    already computed them correctly.  This decides only WHERE the result is allocated.  >   >    Element type: NEVER NARROWER THAN THE VALUE IT DIFFERENTIATES, and never narrower than  >    FLOAT.  Endeavour 165 replaced a hardcoded FLOAT here, whose stated reason -- that fragments  >    are fp32 -- stopped being true when fp64 fragments arrived.  The rule is now the wider of the  >    forward element type and FLOAT:  >   >      half / bfloat16 -> FLOAT   a PROMOTION, and deliberate: endeavour 163 path (a) ships  >                                 16-bit weights with 32-bit gradients.  Unchanged.  >      float           -> FLOAT   unchanged.  >      double          -> DOUBLE  FLOAT would be a DOWNGRADE, silently halving the precision of  >                                 a gradient in the one endeavour that exists for precision.  >   >    Stated that way it needs no further edit for a future element type, and every pre-165  >    kernel emits byte-for-byte what it did.


---
### DEFUN `%MMA-AD-REGISTER-TILE-P`
- **Args**: `(SYM FLAT-ANF)`

  > Endeavor 145 P3b: T when SYM is bound in FLAT-ANF by a make-register-tile constructor.  >    Distinguishes a register accumulator tile from an SLM scratch tile, which the AD walk  >    must treat completely differently at a store.  >   >    Endeavour 163 defect A: the scan now descends into nested bodies, so a tile bound inside  >    a tile-stride (or any loop / branch) body is found.  See the header above.


---
### DEFUN `%MMA-AD-REGISTER-ACCUMULATOR-TILE-P`
- **Args**: `(SYM FLAT-ANF)`

  > T when SYM is a register tile in the ACCUMULATOR role — a make-register-tile with no  >    :operand key.  >   >    Endeavor 146: the store backward needs this narrower question, not %mma-ad-register-tile-p.  >    Gap 4 split the two roles apart at the ADJOINT: an accumulator's adjoint is still a  >    register tile (it is seeded from the destination's gradient by %load-register-tile-acc and  >    staged to SLM by the VJP), while an OPERAND's adjoint is a scratch matrix, because every  >    consumer indexes it as memory and a register tile cannot be written element-wise.  >   >    Asking the broad question after that split emitted %load-register-tile-acc — a REGISTER  >    operation — against a scratch-matrix adjoint, which the analyzer then rejected with  >    `Unsupported form '%LOAD-REGISTER-TILE-ACC' found in function body`.  Operand tiles now  >    fall through to the ordinary store-tile-at backward, which is the memory-shaped edge their  >    memory-shaped adjoint wants.  >   >    Endeavour 163 defect A: the scan now descends into nested bodies, so a tile bound inside  >    a tile-stride (or any loop / branch) body is found.  See the header above.


---
### DEFUN `%MMA-AD-UNSCALE-TILE-ORIGIN`
- **Args**: `(ORIGIN)`

  > Endeavor 145 P3b: recover the original tile-ID G from the coordinate the `store-tile`  >    macro produced, `(* (to-ulong G) (~ (extents~ TILE) i))`.  >   >    A register tile has no extents~, so that scaled coordinate is meaningless for it — but  >    the tile-ID inside is exactly what the register store/load path wants.  Anything that  >    does not match the shape is returned unchanged, so an already-absolute coordinate still  >    works.


---
### DEFUN `%MMA-AD-EXPAND-MMTS-IN-FORM`
- **Args**: `(FORM REG-MAP)`

  > Recursively lower every matrix-multiply-tile-stride in FORM (endeavor 145 P8: the AD path  >    must do this before ANF).  >   >    THE THIRD CALLER.  %mmts-lower has three: the scratch analyzer in analysis/control.lisp,  >    the register pre-lowering in mma.lisp, and this one.  All three destructure through  >    %mmts-parse, so 167's sections reach all three -- but each one independently decides the  >    TILE-SPEC, and this one decided it from REG-MAP alone (the enclosing let's register-tile  >    bindings).  A C-tile declared in the macro's own :let is not in that map, so the spec fell  >    back to the C-tile SYMBOL, which the emitted lowering then binds INSIDE the let that  >    tile-stride's spec is read outside of:  >   >      Crisp compilation failed ... Unknown variable C-TILE  >   >    under --differentiate only, while the forward pass compiled clean.  So the :let binding is  >    consulted first here, exactly as analyze-matrix-multiply-tile-stride-expression does, and  >    REG-MAP remains the fallback for the pre-167 enclosing-let shape.


---
### DEFVAR `*VJP-REGISTRY*`

  > Primitive NAME (upcased string) -> VJP function of (FORM CTX).  >   >    CTX is a plist: :flat-anf :inputs :outputs :local-adj :kernel-pkg.  >   >    The function returns one of:  >      a FORM   -- the backward Crisp source to emit (wrap several in a progn);  >      :inert   -- handled, contributes no gradient (emit nothing);  >      NIL      -- DECLINE: not applicable to this particular form, so the walk's existing  >                  clauses run unchanged.  Declining is what lets a VJP dispatch on a property  >                  of its ARGUMENTS (e.g. store-tile on a register tile vs a scratch tile)  >                  rather than on the head symbol alone.


---
### DEFUN `REGISTER-VJP`
- **Args**: `(NAME FN)`

  > Register FN as the VJP for primitive NAME (a string, matched case-insensitively).


---
### DEFUN `FIND-VJP`
- **Args**: `(HEAD)`

  > The registered VJP for form-head HEAD, or NIL.


---
### DEFUN `%TRY-VJP`
- **Args**: `(FORM CTX)`

  > Dispatch FORM to its registered VJP.  Returns the backward form, :inert, or NIL (decline).  >    NIL is also returned when nothing is registered for the head, so the caller can fall  >    through to the walk's own clauses.


---
### DEFUN `%MMA-VJP-SCALAR-LOWERING`
- **Args**: `(MT NT KT C-ADJ A-OP B-OP A-ADJ B-ADJ A-SRC AOY AOX B-SRC BOY BOX
              PKG &OPTIONAL A-GRAD B-GRAD ACC-ELEM)`

  > The shape-agnostic scalar backward for a tile multiply.  Emitted as ordinary Crisp source,  >    so it lowers through the normal path on either backend and at ANY tile shape.  >   >    dC is materialised from the register accumulator into SLM once, then two collective loops  >    accumulate into the operand adjoints.  Index arithmetic is coerced with to-int because a  >    staging origin can be a ULONG extent expression while the collective's loop vars are INT.


---
### DEFUN `%MMA-VJP-MMA-ADMISSIBLE-P`
- **Args**: `(MT NT KT)`

  > T when the MMA fast path can realise the backward: both backward accumulators (Mt x Kt and  >    Kt x Nt) must decompose into whole hardware accumulator fragments.  This is a PERFORMANCE  >    predicate — declining it selects the scalar lowering, never an error.  >   >    Endeavour 199: and both must FIT the per-thread register budget  >    (%mma-ad-accumulator-fits-registers-p, the predicate endeavour 163 gave the dC adjoint), because  >    %mma-via-tile-backward mints them as register tiles.  A 64x128 wgmma's dB (64 x 128 = 256  >    registers) used to reach make-register-tile's fit check and fail the whole backward.


---
### DEFUN `%VJP-RESOLVE-ANF-VALUE`
- **Args**: `(SYM FLAT-ANF)`

  > Resolve an ANF temp back to the literal it was bound to.  >   >    Coordinate lists reach the walk as temps — `(%ANF-T-1 (0 0))` — because anf-normalize treats  >    a bare list like `(0 0)` as a call and binds it.  (The same pathology turned  >    `(GRID-Y GRID-X GRID-K)` into a call in P8.)  Returns SYM unchanged if it is not such a temp.


---
### DEFUN `%VJP-FRAGMENT-SOURCE`
- **Args**: `(FRAG-SYM FLAT-ANF WHICH)`

  > For a fragment variable bound by (load-fragment-a/b SRC COORDS), return the list  >    (SRC COORD-Y COORD-X), or NIL when FRAG-SYM was not bound that way.  >    WHICH is :a or :b and only selects the expected head.


---
### DEFUN `%VJP-STORE-FRAGMENT`
- **Args**: `(FORM CTX)`

  > VJP for (store-fragment (mma-accumulate C A-FRAG B-FRAG) DEST (TY TX)).  >   >    D = A.B + C stored to DEST, so with dD read from DEST_GRAD at the store's tile:  >        dA[m,k] += sum_n dD[m,n] * B[k,n]  >        dB[k,n] += sum_m A[m,k] * dD[m,n]  >    over one instruction-shaped block (M_n x N_n accumulator, M_n x K_n A, K_n x N_n B), reading  >    the ORIGINAL global operands at their load-fragment origins and scattering with atomic-add!  >    — the same collective + atomic discipline %load-tile-at-bwd uses.  >   >    DECLINES unless the stored value is literally an mma-accumulate over two load-fragment  >    results; anything else falls through to the walk's existing (accurate) error.


---
### DEFUN `%VJP-FRAGMENT-CONSUMED-BY-FUSED-STORE-P`
- **Args**: `(FRAG-SYM FLAT-ANF)`

  > T when FRAG-SYM is an operand of an `(mma-accumulate ...)` that is stored directly by a  >    `store-fragment` — i.e. the chain %vjp-store-fragment already differentiates as a unit.  >   >    Endeavor 146: matches `(cdr v)`, not `(cddr v)` — so the ACCUMULATOR counts too, not just  >    the A and B operands.  For `D = C_acc + A.B` the accumulator's partial is the IDENTITY  >    (dC_acc = dD), and the fused chain stores D straight back into the same handle C_acc was  >    loaded from, so the gradient that flows into that read is already the one sitting in  >    C_GRAD.  Contributing it again would double-count — precisely the reason A and B are  >    :inert here — so the accumulator belongs in exactly the same bucket.  >   >    SCOPE, and it is the same scope %vjp-store-fragment has: this covers the FUSED form only.  >    An mma-accumulate whose result is carried in a register across a loop before being stored  >    still declines, because that needs genuine fragment-valued adjoints (store-fragment being  >    opaque to ANF is what lets the fused form work without them).


---
### DEFUN `%VJP-LOAD-FRAGMENT`
- **Args**: `(FORM CTX)`

  > VJP for load-fragment-a / load-fragment-b.  >   >    Returns :inert when this fragment feeds a fused store-fragment(mma-accumulate ...) chain —  >    %vjp-store-fragment has already scattered the gradient into this operand's global gradient,  >    so contributing again would double-count.  >   >    DECLINES otherwise, so an un-fused fragment use still raises the (accurate) 'no VJP  >    registered' error rather than silently yielding a zero gradient.  Silently dropping a  >    gradient is the failure mode this endeavor hit three times; it is not repeated here.


---
### DEFVAR `*AD-TILE-SRC-MAP*`

  > Alist TILE-SYM -> (GLOBAL-SRC ORIGIN-FORMS) for tiles filled by load-tile-at in the kernel  >    being differentiated.  Bound by generate-backward-walk.


---
### DEFVAR `*AD-SCRATCH-SYMS*`

  > Hash of scratch-tile symbols in the kernel being differentiated.  Bound by  >    generate-backward-walk.


---
### DEFUN `%AD-TILE-READ-P`
- **Args**: `(EXPR)`

  > T when EXPR is an indexed tile read `(~ SYM idx ...)`.


---
### DEFUN `%AD-REWRITE-PRIMAL-TILE-READ`
- **Args**: `(EXPR)`

  > Rewrite a staged-tile read to the equivalent read of its ORIGINAL GLOBAL source, or return  >    EXPR unchanged when the tile has no recoverable source.  Indices are coerced with to-int: a  >    staging origin can be a ULONG extent expression while the loop variables are INT.


---
### DEFUN `%AD-REWRITE-PRIMAL-BINDINGS`
- **Args**: `(BINDINGS)`

  > Apply %ad-rewrite-primal-tile-read to each primal binding's VALUE.


---
### DEFVAR `*AD-REPLAY-PENDING*`

  > Endeavour 149.  Scratch-tile symbols whose PRIMAL value the backward needs but  >    could not resolve -- neither from the tile (empty in the backward) nor from a  >    load-tile-at source map.  Pushed by %AD-CHECK-UNRESOLVED-PRIMALS as the walk  >    discovers them; drained by %AD-REPLAY-FORMS-FOR-SCOPE as enclosing scopes prove  >    able to refill them.  Non-empty when the kernel's top-level sequence closes means  >    nothing could fill the tile, which is the pre-149 refusal.


---
### DEFVAR `*AD-OUTPUT-SYMS*`

  > Endeavour 149.  The &out parameter symbols of the kernel being differentiated.  >    These are the only globals the forward may have mutated (inputs are read-only  >    under --differentiate), so a replayed statement that READS one of these is  >    recomputing from memory whose contents the backward cannot vouch for.


---
### DEFUN `%AD-REPLAY-OP-NAME-P`
- **Args**: `(FORM NAME)`

  > T when FORM is a call to an operator whose symbol-name is NAME.  Compared by name  >    because the AD walk sees symbols from :crisp-language while this code is read in  >    :crisp.compiler.


---
### DEFUN `%AD-REPLAY-BARRIER-P`
- **Args**: `(FORM)`

  > T when FORM is a synchronisation statement.  Barriers are carried into a replayed  >    slice verbatim: staging that needed a barrier in the forward needs the same barrier  >    when it is re-run, and replay must never INVENT one (a barrier synthesised inside a  >    thread-dependent loop would deadlock).


---
### DEFUN `%AD-REPLAY-PLACE-SYM`
- **Args**: `(PLACE)`

  > The symbol a write PLACE targets: SYM for `(~ SYM i ...)`, or NIL when the place is  >    not an indexed access on a symbol.


---
### DEFUN `%AD-REPLAY-FILL-TARGETS`
- **Args**: `(FORM)`

  > Symbols FORM writes through an INDEXED or whole-tile store, at any depth.  >   >    These are the writes that can FILL a tile, so this drives slice selection; it is  >    also what decides observability, since an indexed write to something that is not  >    scratch is a write to memory somebody else can see.  >   >    Bare `(set! SYM v)` is deliberately NOT collected here -- an ANF scalar temp is  >    assigned constantly and none of it is observable.  Scalar writes are checked  >    separately, and only against the &out list.


---
### DEFUN `%AD-REPLAY-SCALAR-WRITE-TARGETS`
- **Args**: `(FORM)`

  > Symbols FORM assigns as a bare `(set! SYM v)`, at any depth.  Used only to catch an  >    assignment to an &out parameter; ANF temps land here too and are ignored.


---
### DEFUN `%AD-REPLAY-READ-SYMS`
- **Args**: `(FORM)`

  > Symbols FORM READS, at any depth: the operand of `(~ SYM ...)` other than in a write  >    place, and the SOURCE operand of load-tile / load-tile-at.  >   >    The write place is skipped deliberately -- `(set! (~ D i) v)` reads nothing from D,  >    and counting it would make every fill look like a read of its own destination.


---
### DEFUN `%AD-REPLAY-SLICE`
- **Args**: `(FORMS TILES)`

  > The statements of FORMS that must be re-run to refill TILES, in forward order, or  >    NIL when this sequence does not fill any of them.  >   >    Taken as the SPAN from the first filling statement to the last, keeping the fillers  >    and any barriers between them, plus any barriers immediately following the last  >    filler.  Two reasons for a span rather than a bare filter: a barrier that sat  >    between two fills was there for a reason, and the barrier that follows the staging  >    is the one that makes the tile visible to the threads that read it.  Statements  >    inside the span that fill nothing are dropped -- they cannot affect the tiles  >    (anything that wrote them would be a filler) and dropping them keeps unrelated work  >    out of the backward.


---
### DEFUN `%AD-REPLAY-CHECK-SAFE`
- **Args**: `(SLICE TILES)`

  > Signals if SLICE cannot be safely re-run in the backward.  TILES is what it fills,  >    used only to make the diagnostic name the value the gradient was after.  >   >    Both refusals name the offending symbol, because a diagnostic the user cannot act  >    on is barely better than a wrong answer.


---
### DEFUN `%AD-REPLAY-FORMS-FOR-SCOPE`
- **Args**: `(FORMS &OPTIONAL INHERITED)`

  > Replay statements this scope can contribute, or NIL.  >   >    FORMS is the scope's FORWARD statement sequence.  Any pending tile this sequence  >    fills is refilled here and struck from *AD-REPLAY-PENDING*; the rest stay pending  >    for an enclosing scope.  Returns forms to splice at the HEAD of the scope's  >    backward body -- ahead of every consumer, because the walk reverses each sequence.  >   >    INHERITED is *AD-REPLAY-PENDING* as it stood when this scope STARTED walking its  >    body, and it is what makes the placement correct rather than merely plausible.  A  >    request already pending on entry was raised by a consumer OUTSIDE this scope, so  >    satisfying it here would put the refill somewhere that does not reach that  >    consumer.  The staging statement's own scope is exactly this case: it contains the  >    fill, but the consumer that needs it is a sibling further along the sequence, and  >    because sequences are emitted in reverse, a refill emitted inside the staging  >    statement's backward runs AFTER the consumer that wanted it -- one iteration late  >    in a loop, never at all outside one.  So only requests raised DURING this scope's  >    own body walk are eligible; everything else travels outward to a scope that  >    encloses both the fill and the consumer.


---
### DEFUN `%AD-REPLAY-FINISH`
- **Args**: `(RESULT FLAT-ANF)`

  > Closes the kernel's top-level sequence: splices any remaining replay into the head  >    of the assembled backward RESULT, and refuses if a primal is still unaccounted for.  >   >    Called from the tail of GENERATE-BACKWARD-WALK, which owns the kernel's top-level  >    statement sequence -- the one scope that has no enclosing scope to pass a request  >    outward to.  Every inner scope has already had its chance as it closed.  >   >    This is where the pre-149 refusal now lives.  Reaching it means no scope, top-level  >    included, contained statements that fill the tile -- a tile built by something the  >    backward genuinely cannot reconstruct.  Refusing is still strictly better than the  >    alternative it replaced: a backward that reads an empty tile and returns zero.


---
### DEFUN `%AD-CHECK-UNRESOLVED-PRIMALS`
- **Args**: `(BINDINGS BODY)`

  > Records a REPLAY REQUEST for each primal bound to an unresolvable scratch-tile read  >    that the backward BODY actually uses as a value.  >   >    Endeavour 149 changed this from an immediate ERROR to a request.  The error was  >    correct as far as it went -- silence here is what bug 037 was, an unavailable primal  >    read as zero -- but this scope cannot know whether an ENCLOSING one is able to refill  >    the tile.  So it registers the need and lets the walk answer it; the refusal now  >    happens at the top-level sequence, where the answer is finally known.  >   >    A tile whose primal is never consumed (a pure accumulator like C-tile, whose old  >    value matters only for its adjoint) is fine and must NOT be requested -- hence the  >    usage test rather than a blanket check.  >   >    BUG 213: 'uses' is closed over the later BINDINGS that read the tile-read binding  >    (%bug213-used-binding-names): a read consumed only through a later binding of the  >    same let is still needed, because the replay re-evaluates that binding.


---
### DEFVAR `*AD-INLINING-FNS*`

  > Names of sub-functions currently being inlined by the backward walk, innermost last.  >    Guards against unbounded expansion on a recursive or mutually-recursive call.


---
### DEFUN `%AD-INLINE-SUB-FN-BACKWARD`
- **Args**: `(FN ARGS EMIT-FN PROCESS-FORM-FN)`

  > BUG 038: emits the backward for a call to differentiable sub-function FN by INLINING its body  >    at the call site and walking it with PROCESS-FORM-FN, the caller's ordinary STATEMENT walker.  >   >    Why the statement walker and not %handle-single-value-backward.  The existing inline path,  >    hof-inline-backward, walks only two-element value bindings, because a HOF's inlined body is  >    consumed for its VALUE.  A staging sub-function has no value worth differentiating — its  >    whole gradient content is in its STATEMENTS, `load-tile` above all.  Routing through  >    process-form-fn means every construct the walker already knows (load/store-tile-at, set!,  >    let, dotimes, if/when, nested calls) applies inside a sub-function body for free, and stays  >    applying as the walker grows.  >   >    The body is substituted (formals -> actual call arguments), ANF-transformed and flattened  >    exactly as hof-inline-backward does, so the forms handed to the walker are the same shape it  >    sees for a kernel body.  Adjoints are NOT renamed: substitution has already rewritten the  >    callee's parameter references to the caller's symbols, so `(~ dst i j)` becomes `(~ C i j)`  >    and the walker mints C_ADJ in the caller's frame, which is where the gradient must land.  >   >    Statements are walked in reverse, matching the PROGN clause's convention that the CALLER  >    reverses.  Returns T when it emitted, NIL when FN cannot be inlined (the caller then falls  >    back to the _GRAD companion path).


---
### DEFUN `%AD-SUB-FN-INLINABLE-P`
- **Args**: `(FN)`

  > Returns T if FN's body was retained and can be inlined into a backward walk.  >   >    Keyed on the RETAINED BODY rather than on *differentiable-functions*, deliberately.  When  >    %generate-backward-companion-ast-body cannot build a companion it UNREGISTERS the function:  >   >        Cannot differentiate function SCALE_INTO: it mutates parameter DST via cell write.  >        This function is not valid in a differentiable kernel.  Unregistering.  >   >    That message overstates its case.  Writing through a tensor parameter is what a staging or  >    fill sub-function is FOR, and it is not a problem for the derivative — only for the companion  >    lowering, whose chain rule threads gradients through returned values and &out grad-handles  >    and so has nowhere to put an in-place write.  Inlining has no such difficulty: after  >    substitution the write is `(set! (~ C i j) ...)` on the CALLER's symbol, which is the same  >    form %gfw-process-set! already differentiates inside a kernel.  So a failed companion must  >    not veto the inline path — otherwise the more expressive lowering is disabled by the less  >    expressive one's limits.  >   >    Excluded: foreign functions (no body exists), HOFs (their own inline path is keyed on the  >    function-valued parameter), functions deliberately marked gradient-inert, and anything  >    already on the inline stack.


---
### DEFVAR `*AD-LOOP-VARS*`

  > Loop variables enclosing the form currently being walked backward, INNERMOST FIRST.  >    Bound by %gfw-process-dotimes.  Used to recover the coordinate at which a ring-staged  >    operand is CONSUMED, which is not recoverable from the forward's load sites (a pipelined  >    ring is filled by a prologue and a prefetch, both for other stages).


---
### DEFUN `%AD-TILE-BASE`
- **Args**: `(OP)`

  > The underlying tile SYMBOL of a tile operand: itself if a symbol, the ring if a  >    `(ring-get RING i)` view.  Shape and staging questions are asked of the base — every slot of  >    a ring has the ring's element shape — while ADJOINT questions keep the view (see  >    %tlc-bwd-adj-name), because slot i's adjoint is slot i of the adjoint ring, not the whole  >    ring.  >   >    Endeavour 163 defect B2: a SYMBOL is first resolved through *ad-view-alias-map*, because ANF  >    hoists a view into a temp — `(%ANF-T-42 (RING-GET A1-RING SLOT))` — and the operand reaching  >    the VJP is then that temp.  A symbol with no alias still answers itself, so an ordinary tile  >    is unaffected.


---
### DEFUN `%AD-RING-LOAD-SITES`
- **Args**: `(FLAT-ANF)`

  > Alist RING-SYM -> list of (GLOBAL-SRC ORIGIN-FORMS), one entry per `load-tile-at` whose TILE  >    argument is a `(ring-get RING i)` view.  ALL sites are kept, unlike %mma-ad-tile-source-map  >    which keeps the first per tile: a pipelined ring has several, and it is their AGREEMENT that  >    carries the information (see %ad-reconcile-ring-origin).


---
### DEFUN `%MMA-AD-TILE-DIMS-MAP`
- **Args**: `(FLAT-ANF)`

  > Alist SYM -> (ROWS COLS) for every compile-time-shaped tile bound anywhere in FLAT-ANF:  >    `(V (make-register-tile T (M N) INIT))`, `(V (make-scratch-matrix T (R C)))`, and — endeavor  >    138 — the RING constructors, whose per-slot dimensions sit in the same position.  A ring is  >    keyed by its own symbol; every slot has the ring's element shape, so a `(ring-get R i)`  >    operand resolves through %ad-tile-base.  >   >    Endeavour 163 defect C: each entry now carries the tile's ELEMENT TYPE as a fourth  >    element, (SYM ROWS COLS ELEM).  Every existing consumer reads only SECOND and THIRD, so  >    the extension is backward compatible; the tile-multiply VJP needs it to stage its backward  >    operands in the forward's element type instead of a hardcoded FLOAT.


---
### DEFUN `%VJP-MMA-ACCUMULATE-VIA-TILE`
- **Args**: `(FORM CTX)`

  > VJP for (mma-accumulate-via-tile (M N K) C-TILE A B [(acc) BODY...]).  >   >    Picks the LOWERING here, inside the VJP, which is the whole point of the registry: the walk  >    never learns the MMA path shape requirements, so they cannot leak back out as a  >    language-level contract.  >   >    Endeavor 150: if BODY fuses an activation onto the accum binding with map-elements!, the  >    chain rule needs dP = dC * f'(P).  A prefix re-stages the operands from their GLOBAL sources,  >    recomputes P into a fresh register tile, and scales the C adjoint through the function's  >    _GRAD twin before the existing backward runs.  The forward kernel is untouched.


---
### DEFVAR `*AD-RING-SLOT-MARKER*`

  > Placeholder standing in for a ring-get index while load-site origins are compared.


---
### DEFUN `%AD-CANON-RING-SLOTS`
- **Args**: `(FORM MARKER)`

  > Rewrite every `(ring-get R <idx>)` in FORM to `(ring-get R MARKER)`.  >    Two load sites of the same ring differ in their slot index by construction — that is what a  >    ring IS — so the index must be normalised away before their origins can be compared.


---
### DEFUN `%AD-SUBST-RING-SLOT`
- **Args**: `(FORM MARKER IDX)`

  > Inverse of %ad-canon-ring-slots: put the consuming operand's own slot index back.


---
### DEFUN `%AD-FORM-MERGE`
- **Args**: `(A B REPL)`

  > A copy of A with the ONE subtree where A and B differ replaced by REPL, or :AMBIGUOUS when  >    they differ in more than one place.  >   >    Used to turn two load sites' stage coordinates into the CONSUMING one: the sites are  >    identical apart from the stage expression, so replacing exactly that with the enclosing loop  >    variable yields the coordinate at which the slot is actually read.


---
### DEFUN `%AD-RECONCILE-RING-ORIGIN`
- **Args**: `(SITES K-VAR &OPTIONAL SLOT-IDX)`

  > Given a ring's load SITES (each (SRC ORIGIN-FORMS)), the innermost enclosing loop variable  >    K-VAR at the consuming site, and the consuming operand's own SLOT-IDX, return  >    (values SRC ORIGIN) or (values NIL NIL) to decline.  >   >    All sites must name the same GLOBAL SOURCE — that is the operand's identity, and a ring fed  >    from two different matrices is genuinely ambiguous.  Origins are compared MODULO the ring  >    slot index (see %ad-canon-ring-slots); components that then agree are kept verbatim, and the  >    single component that still differs is the pipeline stage, replaced by K-VAR.  Zero differing  >    components means an unpipelined ring whose common origin is already right.


---
### DEFUN `%MMA-VJP-OPERAND-REF`
- **Args**: `(OP SRC-MAP DIMS-MAP INPUTS &OPTIONAL RING-SITES)`

  > Resolve an mma-accumulate-via-tile operand to (values SRC OY OX KIND).  >   >      - STAGED  : a scratch tile filled by load-tile-at.  SRC is the ORIGINAL global matrix and  >                  (OY OX) the staging origin.  >      - DIRECT  : the operand IS a global matrix (a kernel parameter read straight by the  >                  fragment loads, as in 132/04-mma-via-tile).  Origin (0 0).  >      - :RING   : a `(ring-get R i)` view.  SRC is the single global matrix every load site names;  >                  the origin is those sites' agreed components with the stage component replaced  >                  by the CONSUMING loop variable (see %ad-reconcile-ring-origin).  A pipelined  >                  ring's own load sites record OTHER stages' origins, which is exactly what made  >                  this look undifferentiable.  >   >    RING-SITES is the %ad-ring-load-sites alist, threaded from the caller because it needs  >    flat-anf.  Absent, ring operands decline, which is the previous behaviour.  >   >    Endeavour 163 defect B: OP is first canonicalised through *ad-view-alias-map*, because ANF  >    hoists a view into a temp and the operand reaching a realistic pipelined kernel's VJP is that  >    temp rather than the view.  A symbol with no alias is unchanged, so every non-ring operand  >    resolves exactly as before.


---
### DEFUN `%MMA-AD-REGISTER-TILE-BINDING-EXISTS-P`
- **Args**: `(SYM FLAT-ANF EXTRA-TEST)`

  > T when SYM has a `(SYM (make-register-tile ...))` binding ANYWHERE in FLAT-ANF -- nested  >    loop and branch bodies included -- whose init form also satisfies EXTRA-TEST (NIL to  >    accept any).  >   >    Mirrors the `thereis` semantics of the flat scans it replaces: it asks whether SOME  >    binding of SYM qualifies, so a symbol bound in two roles answers exactly as before.


---
### DEFUN `%CRISP-NARROW-FLOAT-SCALAR-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC resolves to a FLOAT-category SCALAR narrower than 32 bits -- i.e. `half` or  >    `bfloat16`, both registered as (16 :float) in the type registry.  >   >    Resolves def-type aliases first, exactly as %crisp-float-type-p does, so an alias for half  >    answers T.


---
### DEFUN `%CRISP-NARROW-FLOAT-TENSOR-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC resolves to a tensor whose element is a 16-bit float.  Mirrors  >    %crisp-integer-tensor-type-p, which is the clause this one sits beside.


---
### DEFUN `%NARROW-FLOAT-TENSOR-ELEM-TO-FLOAT`
- **Args**: `(TYPE-SPEC)`

  > Replaces a 16-bit float tensor's element type with FLOAT, preserving rank, address space,  >    alignment and contiguous-term.  Returns TYPE-SPEC unchanged if it is not one.  >    The 6-tuple rebuild mirrors %integer-tensor-elem-to-float exactly.


---
### DEFUN `%MMA-AD-ACCUMULATOR-FITS-REGISTERS-P`
- **Args**: `(DIMS)`

  > T when an (M N) accumulator tile fits the per-thread register budget, so its ADJOINT can be a  >    register tile rather than SLM.  >   >    Mirrors %register-tile-fit-check's arithmetic — (M/16)x(N/8) fragments at 4 fp32 regs each —  >    but ANSWERS rather than signals, because this is a representation choice and not a user error.  >    Like that check it is vacuously true on :spirv, where the driver owns register residency.  >   >    A non-literal or unknown shape answers T, preserving the previous behaviour for anything this  >    cannot reason about.


---
### DEFUN `%AD-DEAD-SCRATCH-SYMS`
- **Args**: `(FORM)`

  > The scratch symbols in FORM that are bound but never used for anything but zeroing.  >   >    Counts every occurrence of each candidate symbol, then subtracts the two shapes that do not  >    constitute a USE: the binding `(V (make-scratch-... ...))` itself, and any `(fill-tile V ...)`.  >    A symbol with nothing left over is dead.


---
### DEFUN `%AD-PRUNE-DEAD-SCRATCH`
- **Args**: `(FORM)`

  > Remove dead scratch bindings, and the fill-tile forms that zero them, from a backward FORM.  >   >    Structural no-op when nothing is dead, which is every kernel whose backward reads everything  >    it allocates.  See the header above for why 154/03's backward allocated 262144 bytes it never  >    touched.


---
### DEFUN `%175-BROADCAST-VJP-FORM`
- **Args**: `(G VALUE-ADJ IDX TAIL WIDTH-FORM ZERO)`

  > The adjoint statement for a broadcast shuffle.  See the section header for the derivation.


---
### DEFUN `%175-RAW-INTEGER-LITERAL`
- **Args**: `(FORM)`

  > The integer value of a raw literal FORM, or NIL.  >   >    Needed because the AD walk sees RAW forms and Crisp spells a typed literal as a SUFFIXED  >    SYMBOL: `2ul` is read by the CL reader as the symbol |2UL|, and only later does  >    %try-parse-typed-literal (src/analysis/core.lisp) turn it into a ulong semantic-literal.  So  >    (integerp (third expr)) is false for exactly the form this VJP is written for.  >   >    Only the INTEGER suffixes are accepted.  A float-suffixed literal (2.0f, 3d) is not a legal  >    lane index, so returning NIL for it is correct rather than merely conservative.


---
### DEFUN `%175-ATOMIC-PLACE-PARTS`
- **Args**: `(PLACE)`

  > TARGET and INDICES of an atomic's place, or NIL if it is not a (~ t i...) form.  >    Matched by symbol-name: a kernel's reader may intern ~ into its own package.


---
### DEFUN `%175-VJP-ATOMIC-LINEAR`
- **Args**: `(FORM CTX SIGN OP-NAME)`

  > Backward rule for an atomic that is LINEAR in its value argument.  >    SIGN is +1 for add!, -1 for sub!.  >    Endeavour 223: a soa-vector member place (m~ SV i..) (%223-soa-member-place-parts) is handled  >    too: SV an output gives x_adj +/-= (m~ SV_GRAD i..); SV an input is refused.


---
### DEFUN `%175-VJP-ATOMIC-REFUSE`
- **Args**: `(FORM CTX OP-NAME WHY)`

  > Backward rule for an atomic Crisp cannot differentiate: refuse, with the reason.


---
### DEFUN `%175-VJP-REDUCE-WARP`
- **Args**: `(FORM CTX)`

  > VJP for reduce-warp: a warp all-reduce is self-transposing, so the backward pass is another  >    reduce-warp of the adjoint.  See the section header.


---
### DEFUN `%175-VJP-REDUCE-WORKGROUP`
- **Args**: `(FORM CTX)`

  > VJP for reduce-workgroup: an all-reduce is self-transposing, so the backward pass is another  >    all-reduce of the adjoint.  See the section header for the derivation and spec 09 for the  >    measured value (64, against 1.0 for the mechanical reversal).


---
### DEFUN `%177-VJP-DEPENDENT-REDUCTION`
- **Args**: `(FORM CTX &OPTIONAL LANE-FORM)`

  > Endeavour 177.  VJP of a dependent all-reduce (reduce-warp, reduce-workgroup):  >      1. a + all-reduce of each clause variable's adjoint -- the result is held by every thread, so its  >         adjoint is the sum of all threads' (padding lanes included: they hold it too).  A clause's  >         :local-scratch-vec, if it names one, is reused for that sum; otherwise the sum gets implicit  >         scratch, as the forward did;  >      2. one call to the combiner's reduction-vjp, whose results REPLACE the variables' adjoints;  >      3. with LANE-FORM (reduce-warp, whose 4th element is active-threads), the active-threads gate --  >         the user's VJP cannot see it (cf. BUG 101).  >    The copy rule (BUG 099) then carries each adjoint back to the pre-reduction variable, which Phase 1a's  >    versioning left as (V%Vn V) ahead of the reduction.


---
### DEFUN `%175-VJP-GRID-REDUCE-ATOMIC`
- **Args**: `(FORM CTX)`

  > VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's  >    adjoint.  One global load per thread -- no atomics, no barriers, no scratch.


---
### DEFUN `%175-VJP-GRID-REDUCE-LAST-MAN`
- **Args**: `(FORM CTX)`

  > VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's  >    adjoint -- identical to grid-reduce-atomic!'s rule, because the two constructs compute the  >    same function by different schedules.  A derivative depends on WHAT is computed, not on how  >    the work was divided, which is worth stating: the elaborate last-man machinery leaves no trace  >    in the backward pass at all.


---
### DEFUN `%175-VJP-GRID-REDUCE-SECOND-STAGE`
- **Args**: `(FORM CTX)`

  > VJP: out[0] is the sum over in-scratch-vec, so each active lane's adjoint lands in that  >    vector at the lane it read.  The reduced var is an OUTPUT of this form -- see the header --  >    so its incoming adjoint is killed rather than propagated.


---
### DEFUN `%175-VJP-GRID-REDUCE-CAS`
- **Args**: `(FORM CTX)`

  > VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's  >    adjoint -- the same broadcast as grid-reduce-atomic! and grid-reduce-last-man!.  >   >    THE FOURTH STRATEGY WITH THE SAME DERIVATIVE, which is the point rather than a coincidence: all  >    four compute the same function by different schedules, and a derivative depends on WHAT is  >    computed, not on how the work was divided or which memory it passed through.  None of the CAS  >    apparatus -- the retry loop, the contention, the election -- leaves any trace in the backward  >    pass.


---
### DEFUN `%175-VJP-ATOMIC-CAS`
- **Args**: `(FORM CTX)`

  > Backward rule for atomic-cas!: refuse.  Its result is which thread won a race, which is not a  >    differentiable function of the inputs -- two runs of the same kernel can legitimately return  >    different values.


---
### DEFUN `%175-VJP-ATOMIC-BINOP`
- **Args**: `(FORM CTX)`

  > Backward rule for atomic-binop!: the + case is atomic-add!'s rule; anything else refuses.  >    Reached only because atomic-binop! is an analyzed form -- as a macro the walk would have seen  >    the CAS loop instead and produced a wrong gradient without complaining.


---
### DEFUN `%175-VJP-ATOMIC-OP`
- **Args**: `(FORM CTX)`

  > Backward rule for atomic-op!: refuse, and say why it is not a recording gap.  >   >    Unlike atomic-binop! -- whose + case survives because a sum's derivative does not care what  >    else landed first -- atomic-op! has NO value argument at all.  It transforms the location in  >    place, so the only derivative on offer is d new / d old = f'(old), and OLD is the value the  >    location happened to hold when this thread won the race.  Every thread applies f once, so the  >    final value (f composed n times) is deterministic, but WHICH RUNG of that composition each  >    thread occupied is not.  So each thread's adjoint differs from run to run on identical inputs,  >    and there is nothing stable to differentiate rather than something merely unrecorded.


---
### DEFUN `%195-ELEM-CATEGORY-OF-TYPE`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 195.  :INTEGER or :FLOAT for the element of a storage-handle (or bare scalar) TYPE-SPEC,  >    else NIL.


---
### DEFUN `%195-PLACE-ELEM-CATEGORY`
- **Args**: `(PLACE CTX)`

  > Endeavour 195.  :INTEGER / :FLOAT for the element of PLACE ((~ SYM ...)), from the kernel's  >    parameter types or, for scratch, the element type named by SYM's make-scratch-* binding in the  >    flat ANF.  NIL when it cannot tell.


---
### DEFUN `%195-VJP-ATOMIC-LOAD`
- **Args**: `(FORM CTX)`

  > Backward rule for atomic-load (endeavour 195, D-195-7): refuse, for EVERY element type.  >   >    An atomic load exists to read a value that some other thread -- or an earlier statement of this  >    one -- published.  Neither reaches the backward pass.  Cross-thread dataflow has no adjoint path  >    at all.  And the backward kernel is a separate launch that replays the forward's BINDINGS but not  >    its STATEMENTS, so a replayed atomic-load reads whatever the memory holds by then, not what the  >    forward saw.  That holds for an integer flag too, whose value can steer the float computation.


---
### DEFUN `%195-VJP-ATOMIC-STORE`
- **Args**: `(FORM CTX)`

  > Backward rule for atomic-store! (endeavour 195, D-195-7).  An INTEGER element: inert -- there is no  >    derivative to carry, just as for atomic-inc!.  Anything else: refuse.  A float atomic-store! exists  >    to hand a value to another thread, and that cross-thread dataflow is invisible to the backward walk;  >    differentiating it as a plain set! would be a silently wrong gradient for whoever reads it.


---
### DEFUN `%200-VJP-SYNC-WAIT`
- **Args**: `(FORM CTX)`

  > Backward rule for sync-wait (endeavour 200).  An arrival sync orders the work BEFORE every arrive  >    ahead of the work AFTER every wait.  The adjoints flow the other way, so in the backward the roles  >    swap: at the mirror of its wait a thread SIGNALS that the adjoints of its after-wait work are  >    published, and at the mirror of its arrive it WAITS for every thread's signal before running the  >    adjoints of its before-arrive work.  The walk runs in reverse, so this wait's mirror is an arrive.  >    Both forms are refused under divergent control, so the arriving and the waiting threads are the same  >    set and the forward's count still applies.  The backward kernel replays the forward's bindings but  >    not its statements, so the replayed handle is a fresh, zeroed counter.


---
### DEFUN `%200-VJP-SYNC-ARRIVE`
- **Args**: `(FORM CTX)`

  > Backward rule for sync-arrive (endeavour 200): the mirror of an arrive is a wait -- see  >    %200-vjp-sync-wait.


---
### DEFUN `%200-VJP-CONSTRUCT-STRUCT`
- **Args**: `(FORM CTX)`

  > Backward rule for %construct-struct (endeavour 200): building an ARRIVAL-SYNC-HANDLE is gradient-inert.  >    The handle is a scheduling object -- an integer counter cell and an integer count -- exactly as a  >    barrier is.  Walked as a struct, its counter CELL was given a scalar adjoint 0.0 that shadowed the  >    cell's paired scratch adjoint ('No matching function overload found for ~ with argument types  >    (FLOAT)').  Every other struct DECLINES, so the walk's own constructor clauses run unchanged.


---
### DEFUN `%201-VJP-ORDERED-WORKGROUP-ID`
- **Args**: `(FORM CTX)`

  > Backward rule for ordered-workgroup-id (endeavour 201): an integer ticket carries no gradient.  The  >    backward kernel replays the binding and so takes its own tickets from its own counter.


---
### DEFUN `%201-VJP-LOOK-BACK-SCAN`
- **Args**: `(FORM CTX)`

  > Backward rule for look-back-scan (endeavour 201, phase 1).  The walk sees forms, not types, so it emits  >    (%look-back-scan-integer-only VALUE): a no-op for an integer VALUE (an integer scan is inert), a  >    compile error naming the gap for a float one (its adjoint, a scan in the opposite tile order, is  >    phase 2).


---
### DEFUN `%224-STRUCT-TEMPLATE-P`
- **Args**: `(HEAD)`

  > Endeavour 224: T when HEAD names a with-template-type DEF-STRUCT template (not a record, not a  >    function template).  Looked up by symbol, then by name, as %instantiate-template-if-needed does.


---
### DEFUN `%224-ENSURE-STRUCT-INSTANCE`
- **Args**: `(TYPE)`

  > Endeavour 224 (O1): when TYPE is an instance (NAME P ...) of a def-struct template, returns its  >    registered instance symbol (e.g. COMPLEX_FLOAT), instantiating the template first when no use  >    or gen- has done so yet.  NIL when TYPE is anything else.


---
### DEFUN `%224-ENSURE-SHADOW-STRUCT`
- **Args**: `(STRUCT-SYM)`

  > Endeavour 224 (O1): makes sure STRUCT-SYM's shadow struct STRUCT-SYM_ADJ exists.  Top-level  >    def-structs get theirs from %inject-shadow-struct-forms; a template instance never passes  >    through there, so its (def-struct S_ADJ ...) is generated from the registered members and  >    compiled (into the module when there is one, as template instantiation does).  Returns the  >    shadow symbol.


---
### DEFUN `%224-CANONICALIZE-INSTANCE-TYPES`
- **Args**: `(TYPE)`

  > Endeavour 224 (O1, O2): TYPE with every def-struct template instance replaced by its instance  >    symbol -- (complex float) -> COMPLEX_FLOAT, (soa-vector (complex float) :global :compact) ->  >    (soa-vector COMPLEX_FLOAT :global :compact) -- each instantiated and given its shadow on  >    demand.  Records (tensor, cell, soa-vector, ...) stay lists; only their arguments are walked.  >    The mangled names are the same either way, so the types are the same types.


---
### DEFUN `%224-CELL-OF-STRUCT-P`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 224: T when TYPE-SPEC is a cell whose element is a struct (a symbol or an instance).


---
### DEFUN `%224-AOS-MEMBER-ACCESSOR-P`
- **Args**: `(ACC STRUCT)`

  > Endeavour 224: T when ACC is m~ for a member m of STRUCT.


---
### DEFUN `%224-INLINE-AOS-MEMBER-READS`
- **Args**: `(FORM AOS-PARAMS)`

  > Endeavour 224: FORM with every (m~ (~ AV i)) -- AV a key of AOS-PARAMS (alist AV -> struct), m a  >    member, one index -- rewritten to the member access (m~ AV i).  The same value (222 D3, 224); in  >    the backward pass it is a member read or place, never a whole struct element.


---
### DEFUN `%224-CANONICALIZE-MEMBER-VIEWS-CORE`
- **Args**: `(BODY PARAMS TYPES)`

  > Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses.  >    222 D3 defines (m~ sv i) as (~ (m~ sv) i); this is the inverse, in the AD path only:  >        (let ((ws (w~ sv))) .. (~ ws i) ..)   ->   .. (w~ sv i) ..  >    so a view read is a member read (gap 2a: atomic-add! into (w~ sv_GRAD i)) and a view write into  >    a soa &out is a member write (gap 2b).  Before this the read reached %handle-tilde-backward as a  >    plain symbol, fell to a SCALAR ws_ADJ, and the gradient was silently ZERO (223/04).  >    PARAMS / TYPES: every kernel parameter (inputs AND outputs) and its type.  >    Conservative: a view symbol is rewritten only if it is the car of exactly ONE cons in BODY (its  >    binding -- so never rebound, never a loop variable), is never set!, and its soa-vector is never  >    rebound.  Anything else is left alone (and logged).  The ws binding itself stays: the stride  >    macros' expansions still use it for the extent.  >    Endeavour 224: the src %223-canonicalize-soa-member-views, renamed (wrapped below), with the  >    member views of a vector of structs (AoS) parameter rewritten too.


---
### DEFUN `%224-AOS-ADJOINT-TYPE`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 224: the gradient type of a vector / tensor of structs TYPE-SPEC: the same shape with  >    the element S replaced by its shadow S_ADJ (made on demand for a template instance), instantiated  >    through valid-parameterized-type-p -- into the module -- before any marshall can register it  >    without IR.  A vector of a shadow already is its own adjoint type.


---
### DEFUN `%224-SHADOW-LEAF-ADJS`
- **Args**: `(ENTRY)`

  > Endeavour 224: the leaf field-adjoint symbols of a *struct-kernel-param-shadows* ENTRY -- (SHADOW  >    . FIELD-ALIST) or a bare FIELD-ALIST, each field (NAME . ADJ-SYM) or (NAME . NESTED-ALIST) --  >    flattened in declaration order, as a companion returns a struct argument's deltas.


---
### DEFUN `%224-REFUSE-WHOLE-STRUCT-ELEMENT-ACCESS`
- **Args**: `(BODY PARAMS TYPES)`

  > Endeavour 224: refuses BODY (the backward pass's, after the member canonicalizations) when it  >    still accesses a WHOLE struct element of a vector / tensor or a cell of structs, (~ p ...).  A  >    struct element has one adjoint per member, and the walk would give it one scalar -- the members'  >    adjoints summed and stored into the first member, a wrong gradient with no diagnostic (a cell  >    of a struct did exactly that).  Returns BODY.  >    Nothing is refused when the kernel has no inputs (*224-backward-inputs* NIL): then no gradient  >    can come out wrong.  (Supersedes the copies above.)


---
### DEFVAR `*224-SC-AOS*`

  > Endeavour 224 scalarizer: alist AoS parameter -> its struct instance symbol.


---
### DEFVAR `*224-SC-DEFAULT-T*`

  > Endeavour 224 scalarizer: the element type T shared by the kernel's template-instance struct  >    parameters, when there is exactly one -- for inlining a body whose T no argument decides (a  >    make-complex of locals).  NIL otherwise.


---
### DEFVAR `*224-SC-COUNTER*`

  > Endeavour 224 scalarizer: fresh-name counter.


---
### DEFVAR `*224-SC-UNKNOWN-FAMILY*`

  > Endeavour 224 scalarizer: the family of a struct operand whose instance is not known.  The  >    kernel's struct family is used when its parameters have exactly one (see %224-scalarize-struct-values).


---
### DEFUN `%224-SC-NAME=`
- **Args**: `(SYM NAME)`

  > Endeavour 224 scalarizer: T when SYM is a symbol named NAME (package-blind, as Crisp is).


---
### DEFUN `%224-SC-FRESH`
- **Args**: `(BASE)`

  > Endeavour 224 scalarizer: a fresh symbol for BASE (a renamed parameter or a member scalar), named  >    BASE%224%N -- a name no source can spell, so it cannot capture or be captured.  Interned in  >    crisp-language, because the walk interns <name>_ADJ in a symbol's own package.


---
### DEFUN `%224-SC-MEMBERS`
- **Args**: `(INSTANCE-OR-HEAD)`

  > Endeavour 224 scalarizer: the member name symbols of a struct -- an instance symbol  >    (COMPLEX_FLOAT), a plain struct, or a struct TEMPLATE head (COMPLEX: from its def-struct).


---
### DEFUN `%224-SC-FAMILY`
- **Args**: `(INSTANCE)`

  > Endeavour 224 scalarizer: the family (template head, or the plain struct) of a struct INSTANCE.


---
### DEFUN `%224-SC-ACCESSOR`
- **Args**: `(MEMBER)`

  > Endeavour 224 scalarizer: the accessor m~ of MEMBER (in MEMBER's package, where it is defined).


---
### DEFUN `%224-SC-TEMPLATE-FN`
- **Args**: `(F)`

  > Endeavour 224 scalarizer: the template-data of F when F names a def-function TEMPLATE.  The first  >    one: a user's with-template-type is registered again by the second compile pass, and the copies  >    are the same definition.


---
### DEFUN `%224-SC-FN-SIGNATURE`
- **Args**: `(TD)`

  > Endeavour 224 scalarizer: (values PARAM-TYPES RETURN-TYPE) of a def-function template TD, from  >    its (declare #'(types.. => ret)).


---
### DEFUN `%224-SC-TYPE-STRUCT`
- **Args**: `(TYPE)`

  > Endeavour 224 scalarizer: when TYPE (a declared param / return type, possibly with template  >    params) is a struct, (values FAMILY-OR-INSTANCE MEMBERS); else NIL.


---
### DEFUN `%224-SC-OPERATOR-FN`
- **Args**: `(OP NARGS STRUCT-FLAGS)`

  > Endeavour 224 scalarizer: for an operator / math function OP with NARGS operands whose struct-  >    ness is STRUCT-FLAGS (a family or NIL per operand), the S-<word> function symbol, as the forward  >    dispatch (%224-try-struct-operator) picks it; NIL when OP is not one or no operand is a struct.


---
### DEFUN `%224-SC-KIND`
- **Args**: `(E ENV)`

  > Endeavour 224 scalarizer: when expression E is struct-valued, (values MEMBERS INSTANCE) --  >    INSTANCE the struct instance symbol when known (it decides T when inlining); else NIL.  >    ENV: alist var -> (:members INSTANCE . ((m . sym)..)) or (:param INSTANCE).  >    (BUG 208: a make-S of a template with literal members, and a template call whose T its  >    arguments decide, now give their instance -- %208-sc-make-instance, %208-sc-bind-tparams.)


---
### DEFUN `%224-SC-OPERATOR-FN-FOR`
- **Args**: `(E KINDS)`

  > Endeavour 224 scalarizer: the S-<word> function of operator form E whose operand KINDS are  >    (MEMBERS INSTANCE) lists (NIL for a scalar operand).


---
### DEFUN `%224-SC-LET-ENV`
- **Args**: `(BINDINGS ENV)`

  > Endeavour 224 scalarizer: ENV extended by LET BINDINGS -- each struct-valued 2-element binding  >    as (:members INSTANCE . ((m . fresh)..)), the rest shadowed out (a scalar name hides a struct).  >    (BUG 208: a multiple-value binding (n1 .. nk e) of a call returning struct values gives each  >    struct name its own entry, %208-sc-value-kinds; its scalar names shadow.)


---
### DEFUN `%224-SC-FOLD`
- **Args**: `(E)`

  > Endeavour 224 scalarizer: an arithmetic operator form with more than two operands folded left,  >    (+ a b c) -> (+ (+ a b) c), as the forward dispatch folds it; any other form unchanged.


---
### DEFUN `%224-SC-GIVE-UP`
- **Args**: `(WHY &REST ARGS)`

  > Endeavour 224 scalarizer: abandon scalarization (the body is left unchanged).


---
### DEFUN `%224-SC-INLINE`
- **Args**: `(F ARGS ENV)`

  > Endeavour 224 scalarizer: (f args..) with F a def-function template, as a LET binding fresh  >    parameters to ARGS around F's body -- template params T bound to the struct arguments' element  >    type (or the kernel's, *224-sc-default-t*).  ARGS are not scalarized here; the LET is.  >    (BUG 208: T is decided by %208-sc-bind-tparams, which also reads literal arguments.)


---
### DEFUN `%224-SC-PROJ`
- **Args**: `(E M ENV)`

  > Endeavour 224 scalarizer: a scalar expression for member M of the struct-valued expression E.


---
### DEFUN `%224-SC-BINDINGS`
- **Args**: `(BINDINGS ENV ENV2)`

  > Endeavour 224 scalarizer: LET BINDINGS rewritten -- a struct-valued (v e) becomes one binding per  >    member, (v.m (proj e m)), in member order; the rest are scalarized.  ENV is before the LET, ENV2  >    after (%224-sc-let-env, whose fresh member names are used).  Crisp's LET is sequential, so each  >    binding sees the ones before it: the projection of binding k uses the env up to k.  >    (BUG 208: a multiple-value binding (n1 .. nk e) whose E returns a struct value, or takes one,  >    becomes one binding per value -- per member for a struct value -- each projecting E  >    (%208-sc-proj-nth); E is inlined once per binding.  Before, the whole binding was scalarized as  >    if it were a call to n1.)


---
### DEFUN `%224-SCALARIZE-STRUCT-VALUES`
- **Args**: `(BODY PARAMS TYPES)`

  > Endeavour 224 (D5): the backward pass's BODY with every struct value scalarized (see the section  >    comment), or BODY unchanged when nothing in it is a struct value or something cannot be  >    scalarized.  PARAMS / TYPES: the kernel's parameters and their (canonicalized) types; a by-value  >    struct parameter stays whole (the shadow machinery owns it) and is read with (m~ z).  >    (BUG 208: it also runs when no parameter is a struct but the body builds struct values --  >    make-complex, (twiddle f) -- and their families join the parameters' for an operand of unknown  >    instance, %208-sc-body-families.)


---
### DEFUN `%224-SC-SCAL`
- **Args**: `(FORM ENV)`

  > Endeavour 224 scalarizer: FORM with its struct values scalarized (see the section comment).  >    (Supersedes the copy above: the member of (m~ x) is named in m~'s own package -- an uninterned  >    one made (m~ z) on a by-value struct parameter intern its accessor in package NIL.)


---
### DEFUN `%225-SCRATCH-STRUCT-NAME`
- **Args**: `(TYPE)`

  > Endeavour 225 (BUGs 203, 204): the def-struct symbol a scratch tile of element TYPE holds -- TYPE  >    itself when it names a struct, or the instance struct (COMPLEX_FLOAT) of a template instance  >    such as (complex float), instantiated on demand (BUG 206) -- or NIL when TYPE is not a struct  >    (float, ulong, :match-workgroup-size, ...).


---
### DEFUN `%225-FFT-VJP`
- **Args**: `(FORM CTX)`

  > Endeavour 225 (D3): the VJP of (%225-fft-planar! RE IM :inverse INV :norm NORM) -- the same planar  >    transform on the adjoint vectors RE_ADJ / IM_ADJ, with :inverse flipped and the scale kept: a  >    transform s F (F the DFT matrix) has the backward s F^H, and F^H is the inverse transform without  >    its 1/N.  So :backward <-> :forward swap (fft! :backward, scale 1, goes back by the unnormalized  >    inverse, ifft! :forward), and :ortho / :none stay.  Linear: no primal value is needed.  The  >    transform's own entry and exit barriers order it against the adjoint scatters around it.


---
### DEFUN `%225-PLAN-TOP-LEVEL-REPLAY`
- **Args**: `(FLAT-ANF BACKWARD)`

  > Endeavour 225 (BUG 209): the statements of the TOP-LEVEL sequence FLAT-ANF to re-run in the primal  >    replay -- those that fill a scratch tile which a top-level binding reads, whose value BACKWARD uses,  >    and which has no recoverable global source (Endeavour 149's test, at the top level).  The slice  >    and its safety check are 149's (%ad-replay-slice, %ad-replay-check-safe).  Returns an alist  >    ((B1 B2 ...) . STATEMENT): the top-level binding symbols before STATEMENT, nearest first.  >    BUG 212: also plans the top-level statements that set!s a scalar a later statement reads  >    (%bug212-plan-top-level-statement-replay), in the same format.  >    BUG 213: 'uses' is closed over later top-level bindings (%bug213-used-binding-names).


---
### DEFUN `%208-SC-LITERAL-TYPE`
- **Args**: `(E)`

  > BUG 208 scalarizer: the Crisp type of literal E -- an unsuffixed float FLOAT, an integer INT, a  >    suffixed literal (1.0d, 5ul ..) its suffix's type -- or NIL when E is not a literal.


---
### DEFUN `%208-SC-FN-RETURN-TYPES`
- **Args**: `(TD)`

  > BUG 208 scalarizer: every return type of def-function template TD, from its  >    (declare #'(types.. => r1 r2 ..)); NIL when it declares none.


---
### DEFUN `%208-SC-BIND-TPARAMS`
- **Args**: `(TD ARGS ENV)`

  > BUG 208 scalarizer: an alist template parameter -> type for a call of def-function template TD  >    on ARGS.  A struct argument of known instance decides the parameters of its declared type  >    ((complex T) against COMPLEX_FLOAT: T = float).  A parameter no such argument decides is taken  >    from literal arguments when EVERY argument whose declared type mentions it is a literal of one  >    type -- (twiddle 0.25): T = float, the instance the forward pass builds.  A non-literal operand  >    would decide it in the forward pass (a literal takes the type of the operand it meets), so then  >    it stays unbound.


---
### DEFUN `%208-SC-INSTANCE`
- **Args**: `(TYPE TBIND)`

  > BUG 208 scalarizer: the struct instance symbol of declared TYPE ((complex T)) once TBIND binds  >    its template parameters (COMPLEX_FLOAT), instantiated on demand; NIL when TYPE is not a struct  >    template instance or a parameter is unbound.


---
### DEFUN `%208-SC-MAKE-INSTANCE`
- **Args**: `(S E)`

  > BUG 208 scalarizer: the instance of (make-S :m v ..) E for a ONE-parameter struct template S when  >    every member value is a literal of one type ((make-complex :real 1.0 :imag 2.0): COMPLEX_FLOAT);  >    else NIL (a non-literal member decides T in the forward pass).


---
### DEFUN `%208-SC-VALUE-KINDS`
- **Args**: `(E ENV)`

  > BUG 208 scalarizer: for a call E of a template function (or struct operator) returning SEVERAL  >    values, one entry per value -- (MEMBERS INSTANCE) for a struct value, NIL for a scalar; NIL when E  >    is not such a call.


---
### DEFUN `%208-SC-MULTI-BINDING-P`
- **Args**: `(B)`

  > BUG 208 scalarizer: T when LET binding B binds several names to one expression (n1 .. nk e).


---
### DEFUN `%208-SC-PROJ-NTH`
- **Args**: `(E K M ENV)`

  > BUG 208 scalarizer: a scalar expression for value K of multiple-value expression E -- member M of  >    it when M is non-NIL (a struct value), the value itself when M is NIL.  E is a (return ..), a LET  >    or IF around one, or a template function / struct operator call, inlined.


---
### DEFUN `%208-SC-BODY-FAMILIES`
- **Args**: `(BODY)`

  > BUG 208 scalarizer: the struct families BODY builds values of -- S for each (make-S ..) of a  >    struct or struct template, and the family of every struct a called def-function template  >    returns.  The scalarizer runs when this is non-empty, and an operand of unknown instance takes  >    the family when there is exactly one.


---
### DEFVAR `*BUG212-REPLAY-VARS*`

  > BUG 212.  The version symbols %bug212-version-scalar-writes minted for a variable that a COMPOUND  >    statement (a loop or a conditional) set!s and a later statement reads.  Each was bound to the  >    variable's value just before that statement, so the backward must RE-RUN the statement (sliced to  >    its scalar computation) right after the binding for the version to hold its post-statement value  >    -- see %bug212-scope-statement-replay (nested scopes) and %bug212-plan-top-level-statement-replay (the  >    kernel's top-level sequence).  Reset by %bug212-version-scalar-writes for each backward kernel.


---
### DEFVAR `*BUG212-VERSION-COUNTER*`

  > BUG 212.  Counter for the NAME%Rn version symbols %bug212-version-scalar-writes mints; reset per  >    backward kernel so the generated names are deterministic.


---
### DEFUN `%BUG212-NAME=`
- **Args**: `(SYM NAME)`

  > BUG 212.  T when SYM is a symbol whose name is NAME (the AD walk sees :crisp-language symbols).


---
### DEFUN `%BUG212-CAR-SAFE`
- **Args**: `(X)`

  > BUG 212.  (car X) when X is a cons, else NIL.


---
### DEFUN `%BUG212-HEAD`
- **Args**: `(FORM)`

  > BUG 212.  The upper-case operator name of FORM, or NIL when FORM is not a call on a symbol.


---
### DEFUN `%BUG212-CONDITIONAL-HEAD-P`
- **Args**: `(FORM)`

  > BUG 212.  T when FORM is a conditional statement: if / when / unless / cond, with or without +.


---
### DEFUN `%BUG212-COMPOUND-P`
- **Args**: `(FORM)`

  > BUG 212.  T when FORM is a statement that holds other statements: a counted loop, a  >    conditional, a progn or a let.


---
### DEFUN `%BUG212-MENTIONS-P`
- **Args**: `(FORM SYM)`

  > BUG 212.  T when SYM occurs anywhere in FORM (a cheap over-approximation of 'reads SYM').


---
### DEFUN `%BUG212-BOUND-WITHIN`
- **Args**: `(FORM)`

  > BUG 212.  The symbols FORM binds anywhere inside it: let binding names and counted-loop  >    variables.  A set! of one of these is local to FORM.


---
### DEFUN `%BUG212-SET-TARGETS`
- **Args**: `(FORM)`

  > BUG 212.  The symbols FORM assigns with a bare (set! SYM v), at any depth.


---
### DEFUN `%BUG212-SUBST`
- **Args**: `(FORM ALIST)`

  > BUG 212.  FORM with each variable in ALIST ((OLD . NEW) ...) replaced, respecting scope: a let  >    binding (sequential -- Crisp's let is) or a counted-loop variable that rebinds OLD hides it from  >    the rest of the bindings and the body.  Operator heads are never replaced.


---
### DEFUN `%BUG212-FRESH-VERSION`
- **Args**: `(VAR)`

  > BUG 212.  A fresh version symbol VAR%Rn, interned beside VAR.


---
### DEFUN `%BUG212-VERSIONABLE-P`
- **Args**: `(VAR ENV)`

  > BUG 212.  T when VAR is a scalar local this pass may version: let-bound (in ENV, an alist  >    VAR -> INIT), and not a tile, scratch object or other MAKE-... allocation, nor a loop variable.


---
### DEFUN `%BUG212-VERSION-SCALAR-WRITES`
- **Args**: `(BODY)`

  > BUG 212.  The AD path's pre-ANF pass: versions every scalar set! that BUG 100's top-level  >    versioning cannot reach -- inside a loop, a conditional or a nested scope -- whose variable is  >    read after it (see %bug212-seq).  Before it, the backward replayed such a variable at its BINDING:  >        (let ((s 0.1)) (dotimes (i 4) (set! s (+ s (* (~ w i) (~ v i))))) (set! (~ u j) (* s s)))  >    gave d/dv = 2 * 0.1 * w (226/06).  Resets *bug212-replay-vars* and the version counter.


---
### DEFUN `%BUG212-REPLAY-PURE-P`
- **Args**: `(VALUE)`

  > BUG 212.  T when the binding VALUE has no side effect: no store, atomic, transform or barrier.


---
### DEFUN `%BUG212-SLICE`
- **Args**: `(FORM)`

  > BUG 212.  FORM (a forward ANF statement) reduced to what recomputes its SCALAR results: let  >    bindings (each must be pure, or the replay refuses), counted loops (with the backward's plain  >    head), conditionals (plain heads), progn and bare (set! SYM v).  Everything else -- stores,  >    atomics, transforms, barriers, calls made as statements -- is dropped: it cannot change a local  >    scalar.  NIL when nothing is left.


---
### DEFUN `%BUG212-REPLAY-CHECK`
- **Args**: `(SLICE VARS)`

  > BUG 212.  Refuses a replay SLICE (recomputing VARS) that cannot be re-run in the backward: one  >    that reads an &out parameter (the backward is a separate launch) or a hand-filled scratch tile  >    (empty in the backward; not replayed for this case yet).  A tile staged by load-tile-at is read  >    from its global source instead (%ad-rewrite-primal-tile-read).  Returns the slice to splice.


---
### DEFUN `%BUG212-REPLAY-FOR`
- **Args**: `(VARS FORMS)`

  > BUG 212.  The first statement of FORMS that set!s one of VARS, sliced and checked for replay  >    (%bug212-slice, %bug212-replay-check), or NIL when no statement of FORMS does.


---
### DEFUN `%BUG212-SCOPE-STATEMENT-REPLAY`
- **Args**: `(BINDINGS BODY)`

  > BUG 212.  For a NESTED let whose BINDINGS include versions in *bug212-replay-vars*: the statement of  >    its forward BODY that set!s them, sliced, to re-run ahead of the scope's backward body (so every  >    reader, all of which follow that statement, sees its result).  A list of forms, or NIL.


---
### DEFUN `%BUG212-PLAN-TOP-LEVEL-STATEMENT-REPLAY`
- **Args**: `(FLAT-ANF)`

  > BUG 212.  For the kernel's TOP-LEVEL sequence FLAT-ANF: each version in *bug212-replay-vars* bound  >    there gets the first later statement that set!s it, sliced, planned for the primal replay LET in  >    *225-top-level-replay*'s format ((B1 B2 ...) . STATEMENT) -- the top-level binding symbols before  >    the statement, nearest first -- so %ad-assemble-primal-replay splices it just after them.


---
### DEFUN `%BUG212-CHECK-CONDITIONAL-REPLAY`
- **Args**: `(THEN-FORM ELSE-FORM BACKWARD-FORMS)`

  > BUG 212.  A conditional that set!s a replayed version (*bug212-replay-vars*) is re-run before its own  >    backward, so inside that backward the version already holds its value AFTER the conditional.  That  >    is exact when the branch's derivatives never read the version's primal (s := s + x); when they do  >    (s := s * x) the gradient would be silently wrong, so refuse -- BUG 105's rule for loops, applied  >    to a conditional.


---
### DEFUN `%BUG212-USER-NAME`
- **Args**: `(SYM)`

  > BUG 212.  The name the user wrote for SYM: a version symbol V%Rn minted by  >    %bug212-version-scalar-writes (or a chain of them) prints as V.


---
### DEFUN `%BUG212-INTERIOR`
- **Args**: `(FORM TOP ENV)`

  > BUG 212.  FORM with every statement sequence INSIDE it versioned (%bug212-seq).  TOP is true while  >    FORM is still in the kernel's top-level sequence (which flatten-anf-body flattens and BUG 100  >    versions): a let's body stays top-level, a loop's or conditional's body does not.  An atom (a  >    section marker such as :epilogue) is returned as it is.


---
### DEFUN `%BUG212-SEQ`
- **Args**: `(STMTS TOP OWNED ENV)`

  > BUG 212.  Versions the scalar writes of the statement sequence STMTS that BUG 100 cannot reach.  >    A statement that set!s a let-bound scalar V which a LATER statement of STMTS reads becomes  >        (set! V e) ; rest           ->  (let ((V%Rn e))  rest[V -> V%Rn]  [(set! V V%Rn)])  >        S ; rest   (S compound)     ->  (let ((V%Rn V))  S[V -> V%Rn]  rest[V -> V%Rn]  [(set! V V%Rn)])  >    The first is straight-line versioning -- BUG 100's rule, which BUG 100 applies only to the  >    kernel's top level (TOP true here: left to it).  The second gives the backward a binding to  >    re-run S after: V%Rn is pushed on *bug212-replay-vars*, and the replay hooks re-run S, sliced to  >    its scalar computation, right after the binding -- so a reader after S sees S's result, and a  >    reader before S still sees V.  The write-back (set! V V%Rn) is emitted when V is not bound by  >    the scope that owns STMTS (OWNED): the value must still reach the enclosing scope, or the next  >    iteration of an enclosing loop.  ENV is an alist VAR -> INIT of the let-bound variables in scope.  >    Nothing is versioned across a section marker (a keyword statement such as :epilogue): wrapping  >    the rest of the sequence would move the marker into a different let.


---
### DEFUN `%BUG213-USED-BINDING-NAMES`
- **Args**: `(BINDINGS BACKWARD)`

  > BUG 213.  The names among BINDINGS (two-element (NAME VALUE) forms, in forward order; other forms  >    are skipped) whose PRIMAL VALUE the backward needs: those BACKWARD mentions, closed over the later  >    bindings that read them.  A tile read (%anf-t-49 (~ tile__real j)) used only through a later  >    binding of the same sequence, (sa (+ ... %anf-t-49)), is needed when sa is: the primal replay  >    re-evaluates sa from %anf-t-49, so the tile must be refilled.  The old test asked only whether  >    BACKWARD mentions %anf-t-49 itself, and it never does -- the replay read an empty tile, silently.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\codegen.lisp`

### DEFUN `%COOP-LENGTH`
- **Args**: `(BUILDER MODULE MAT-VAL ELEM-LLVM ROWS COLS USE)`

  > Emit OpCooperativeMatrixLengthKHR(MAT-VAL) -> i32, the number of components THIS  >    invocation holds.  Runtime value by design (see the header).  >   >    The name carries a _use_rows_cols suffix for the same reason the Load/Store builtins do:  >    %coop-call reuses a declaration by NAME, so two different coop types under one name would  >    collide on the second call's signature.  The translator matches on the prefix — verified  >    by a one-off spike during endeavour 150, which emitted the real instruction.


---
### DEFUN `%COOP-ACCESS-CHAIN`
- **Args**: `(BUILDER MODULE MAT-PTR IDX-I64)`

  > Emit OpAccessChain(MAT-PTR, IDX) -> ptr to component IDX of the cooperative matrix that  >    MAT-PTR points at.  Needs no name suffix: with opaque pointers the signature is  >    (ptr, i64) -> ptr for every coop type.


---
### DEFVAR `*CLUSTER-DEGRADE-WARNED*`

  > Kernels we have already emitted the cluster-degrade diagnostic for, so a  >    multi-pass compile does not repeat it once per pass.


---
### DEFUN `%WARN-CLUSTER-DEGRADED`
- **Args**: `(KERNEL-NAME DECLARED)`

  > Endeavor 152 rung 05: a kernel declaring cluster-size on a target without cluster  >    support still computes the correct answer -- every multicast becomes an ordinary  >    per-workgroup load and the traffic reduction the declaration was written for is  >    simply gone, with nothing in the output to reveal it.  >   >    Unlike sync-cluster, whose degrade to sync-workgroup is semantically exact and free,  >    THIS degrade costs bandwidth.  So it is never silent.


---
### DEFUN `%RECORD-EFFECTIVE-CLUSTER-DIMS`
- **Args**: `(KERNEL-NAME DIMS)`

  > Write the effective cluster extent into KERNEL-NAME's dispatch plist.  >    Returns T if this is the first time (so the caller may warn once).


---
### DEFUN `%APPLY-CLUSTER-DIMS-ATTRIBUTE`
- **Args**: `(FUNC SEMANTIC-FUNCTION MODULE)`

  > Endeavor 152: stamp the cluster dimensions on a PTX entry point, and record what  >    was actually built.  >   >    Emits the nvvm.cluster_dim function attribute, which LLVM 21 lowers to  >    .explicitcluster + .reqnctapercluster x, y, z on the .entry.  Baking the shape into  >    the PTX is what makes the host/kernel agreement DRIVER-ENFORCED rather than a  >    convention the hoisting code is trusted to honour.  >   >    Gated on CAPABILITY, not merely on the backend: clusters need sm_90+, so a default  >    (sm_80) PTX compile degrades to extent 1 and warns rather than emitting a directive  >    the target cannot honour.


---
### DEFUN `%EFFECTIVE-OCCUPANCY-TARGET`
- **Args**: `(KNAME)`

  > Endeavour 182.  The threads-per-compute-unit target for entry point KNAME, and where it came from:  >    (values N :declared), (values N :profile), or NIL.  A declaration always wins -- including  >    (occupancy-target nil), which turns the bound off.  The profile's :stream-occupancy-target applies  >    only to a kernel whose own body has a stream loop.


---
### DEFUN `%REPORT-REGISTER-BUDGET`
- **Args**: `(KNAME)`

  > BUG 135.  Warns when the registers KNAME is known to reserve exceed a declared budget.  The  >    estimate counts explicit reservations only, so a kernel can exceed its budget without this  >    firing.  Also says when a normative (max-registers N) has no lowering on this backend.


---
### DEFUN `%APPLY-OCCUPANCY-BOUND`
- **Args**: `(FUNC KNAME MODULE)`

  > Endeavour 182.  On PTX, stamps entry point FUNC with its launch bounds for its occupancy target:  >    "nvvm.maxntid" (the workgroup extents) and "nvvm.minctasm" (target / workgroup size, the minimum  >    number of resident workgroups per compute unit), which LLVM lowers to .maxntid / .minnctapersm.  >    ptxas derives its register budget from them.  Nothing on other backends: launch bounds are a PTX  >    construct.  A PROFILE target this kernel cannot express (no compile-time workgroup size, or a  >    workgroup bigger than the target) is skipped with a note; a DECLARED one was refused at analysis.  >   >    BUG 135: a workgroup above *launch-bound-workgroup-threshold* gets "nvvm.maxntid" with no target,  >    because ptxas then keeps the kernel under the true launch ceiling (168 registers at 288 threads).  >    Below it the bound must NOT be automatic: it cannot help, and on every kernel it changed the code of  >    229 of 408 and raised registers in 106, which lowers occupancy.  (occupancy-target nil) still  >    means no bounds at all.  A (max-registers N) becomes "nvvm.maxnreg".


---
### DEFVAR `*TMA-COPY-MULTICAST*`

  > semantic-nvvm-tma-tile-copy node -> the cluster dims it should multicast across.  >    Mirrors *tma-copy-ws-leader* (Endeavor 140), which exists for the same reason:  >    the node struct cannot gain a slot from an overlay.


---
### DEFUN `%GEN-NVVM-CLUSTER-BARRIER`
- **Args**: `(BUILDER)`

  > Inline PTX: barrier.cluster.arrive; barrier.cluster.wait;  >   >    The non-`.relaxed` form, deliberately: it carries release/acquire ordering, which is what  >    publishes this workgroup's mbarrier initialisation to its peers.  The relaxed form would  >    rendezvous without ordering and reintroduce the race it exists to close.  >   >    Matches what NVIDIA's own cooperative_groups cluster_group::sync() emits (verified by  >    compiling it with nvcc -arch=sm_90a -ptx; see 00-verification-findings.md Q2).


---
### DEFUN `%MODULE-HAS-CLUSTER-P`

  > T if any kernel in the module being compiled declares a cluster of extent > 1.  >    Gates the entry fence so a kernel without clusters emits byte-identical PTX.


---
### DEFVAR `*SIGNAL-CLUSTER-EXTENT*`

  > semantic-signal node -> cluster group extent, when its barrier is :mode :cluster.  >    A side table because the struct cannot gain a slot from an overlay — the same pattern  >    Endeavor 140 used for *tma-copy-ws-leader*.  Keyed by node identity, so a stale entry is  >    unreachable from a fresh compile's nodes.


---
### DEFUN `%GEN-NVVM-MBARRIER-ARRIVE-CLUSTER`
- **Args**: `(BUILDER PEER-ADDR-I32)`

  > Inline PTX: mbarrier.arrive.shared::cluster.b64 _, [$0];  >    Arrives on a PEER workgroup's mbarrier.  The `.shared::cluster` scope is the whole point —  >    plain `.shared` (or the llvm.nvvm.mbarrier.arrive.shared intrinsic) arrives LOCALLY, which  >    would release a barrier nobody is waiting on.


---
### DEFVAR `*CLUSTER-BARRIER-NODES*`

  > semantic-make-async-barrier node -> cluster group extent, for scaling the mbarrier init  >    count.  Side table because the struct cannot gain a slot from an overlay.


---
### DEFUN `%GEN-NVVM-MAPA-SHARED-CLUSTER`
- **Args**: `(BUILDER ADDR-I32 RANK-I32)`

  > Map a shared-memory address in THIS workgroup's view to the same offset in the workgroup with  >    the given cluster rank, returning a shared-window u32 suitable for  >    mbarrier.arrive.shared::cluster.  >   >    The conversion through GENERIC is required, not incidental: `mapa` operates on generic  >    addresses.  Handing it a raw shared-window offset silently yields an unmapped address, so the  >    subsequent arrive lands on the CALLER'S OWN barrier -- the exact bug this fix repairs, caught  >    on hardware as `Address 0x0 is not located in executing CTA`.


---
### DEFPARAMETER `*CRISP-DYNAMIC-SMEM-SYMBOL*`

  > Name of the external addrspace(3) symbol standing for the start of the kernel's DYNAMIC  >    shared memory -- the LLVM spelling of CUDA's `extern __shared__`.  One per module.


---
### DEFUN `%PTX-DYNAMIC-SMEM-BASE`
- **Args**: `(BUILDER MODULE)`

  > i64 address of the EXECUTING CTA's dynamic shared-memory window.  >   >    Declares (once per module) an external addrspace(3) symbol and ptrtoints it.  Because the  >    symbol carries no initializer it stays a DECLARATION, which NVPTX emits as  >    `.extern .shared .align 128 .b8 __crisp_dynamic_smem[]` -- resolved by the hardware to the  >    executing CTA's own window, including the cluster rank bits.  Aligned to 128, which is what cp.async.bulk.tensor  >    requires of a shared destination; the tensors themselves are packed from it by  >    the hoister's layout.


---
### DEFUN `%GEN-MULTICAST-MASK-VALUE`
- **Args**: `(BUILDER MODULE PLAN)`

  > The i16 ctaMask for THIS workgroup's multicast group: PATTERN << (position on the  >    non-group axes).  When every clustered axis is in the group -- the 1-D case -- there are no  >    non-group axes, the shift vanishes and this folds back to the old compile-time constant.


---
### DEFUN `%GEN-MULTICAST-LEADER-PRED`
- **Args**: `(BUILDER MODULE PLAN &OPTIONAL ROT-SRC)`

  > True in exactly ONE workgroup per multicast group.  >   >    With ROT-SRC (an i32 that advances once per pipeline stage -- in practice the mbarrier  >    address) and a single-axis group, the issuing duty ROTATES: the CTA at position  >    `rot-src mod extent` along the group axis issues this stage.  Over a ring of stages every  >    member takes a turn, so no single CTA is a standing bottleneck.  >   >    Without ROT-SRC, or for a multi-axis group, falls back to the original static leader (position  >    0 on every group axis).  Both are correct; only the distribution of work differs.


---
### DEFUN `GET-OR-CREATE-DI-TYPE`
- **Args**: `(CRISP-TYPE DI-BUILDER DI-TYPE-CACHE)`

  > Gets a DIBasicType from a cache or creates it if it doesn't exist.


---
### DEFUN `GENERATE-DEBUG-INFO`
- **Args**: `(DI-BUILDER DI-COMPILE-UNIT FUNC FN-NAME FN-LOC RETURN-TYPE
              PARAM-NODES LOCATION-MAP)`

  > Generates and attaches DWARF debug info for the function.


---
### DEFUN `%PTX-ENTRY-ILLEGAL-ADDRSPACE-P`
- **Args**: `(AS)`

  > PTX kernel entry-point param pointers may not target shared (NVPTX  >    addrspace 3) or local (NVPTX addrspace 5).  Both are per-block /  >    per-thread state spaces with no addressable launch-time value, and  >    the CUDA driver rejects any cubin whose entry sig declares such  >    a pointer.


---
### DEFUN `%PTX-ENTRY-DEMOTE-TYPE`
- **Args**: `(TY)`

  > If TY is a pointer in an illegal-for-PTX-entry addrspace, returns  >    i64 (the demoted form Crisp passes at the kernel boundary).  >    Otherwise returns TY unchanged.


---
### DEFUN `%VERIFY-PTX-ENTRY-EXPANDED-TYPES`
- **Args**: `(EXPANDED-TYPES FN-NAME)`

  > Walks an already-demoted EXPANDED-TYPES list and ERRORs if any entry  >    is still an illegal-for-entry pointer (shared/local).  Called from  >    inside CREATE-LLVM-FUNCTION-TYPE on the post-demotion list, so this  >    should never fire in correct code — it's a belt-and-suspenders check  >    for future regressions where a new pointer-producing path slips past  >    %PTX-ENTRY-DEMOTE-TYPE.  >   >    We check expanded LLVM types rather than walking the live func via  >    llvm-count-params because we already have the list at the demotion  >    site and there's no Crisp binding for LLVMCountParams (avoiding the  >    need to plumb a new foreign binding through llvm-bindings-overlay).


---
### DEFUN `%PTX-ENTRY-RESTORE-SHARED-PTRS-FOR-IMPLODE`
- **Args**: `(BUILDER COMPONENTS TYPE-SPEC MODULE IS-ENTRY-POINT)`

  > Counterpart to the demoter: at the receive site, the kernel's LLVM param at a demoted slot  >    is now an i64.  IMPLODE-VALUE expects a pointer in the original addrspace there, so  >    inttoptr each demoted component back before packing.  >   >    Endeavor 152 fix B: for addrspace 3 (SHARED) the incoming i64 is a byte OFFSET chosen by  >    the hoister, not an address.  The executing CTA's dynamic shared-memory window base is  >    added to it first, so the result is CTA-relative.  addrspace 5 (thread-local) is left  >    exactly as it was -- it has no window base to speak of.  >    Endeavour 226 step 4b: a scratch TENSOR's (vector / matrix / tensor) offset is ASSUMED to be a multiple of  >    *226-shared-tensor-align* (every launcher lays them out so); a cell's is not.


---
### DEFUN `INITIALIZE-FUNCTION-PARAMETERS`
- **Args**: `(BUILDER FUNC PARAM-NODES MODULE VAR-ENV &OPTIONAL IS-ENTRY-POINT)`

  > Allocates stack space and stores function parameters.  >    When IS-ENTRY-POINT is non-NIL and *TARGET-BACKEND* is :PTX, restores  >    any param components that the kernel-entry demoter swapped from  >    shared/local pointer to i64 (see header comment in this overlay).


---
### DEFUN `%APPLY-DENORMAL-ATTRIBUTE`
- **Args**: `(FUNC MODULE)`

  > Endeavor 126: stamp the `denormal-fp-math` (and `-f32`) function attribute on FUNC  >    per *denormal-handling* — :ftz -> "preserve-sign,preserve-sign" (flush subnormals),  >    :preserve -> "ieee,ieee" (strict IEEE). NVPTX honours these directly; the SPIR-V  >    DenormFlushToZero execution mode is emitted separately. Applied to every function.


---
### DEFUN `%EMIT-SPIRV-DENORM-EXECUTION-MODE`
- **Args**: `(FUNC MODULE)`

  > Endeavor 126: emit an !spirv.ExecutionMode metadata entry on kernel FUNC so the  >    LLVM->SPIR-V translator emits DenormFlushToZero (4460, :ftz) or DenormPreserve  >    (4459, :preserve) at width 32. The `denormal-fp-math` attribute alone does NOT  >    reach SPIR-V (verified 2026-07-01), so this is required for the choice to take  >    effect on the SPV/L0 path. Per-entry-point; SPV target only.


---
### DEFVAR `*KERNEL-CACHE-HINT-TABLE*`

  > Endeavour 192.  LLVM entry-point name (string) -> list of  >    (PHYSICAL-PARAM-INDEX INTENT PREFETCH READONLY-P), one entry per storage-handle POINTER  >    parameter that carries a :cache hint and/or is read-only (read-only-ness lets the post-opt pass  >    re-apply !invariant.load, which -O3 drops on lane-accessed vector loads -- BUG 134).  >    Written by ensure-opencl-kernel-metadata for every entry point (an empty list overwrites a  >    stale entry); read by %apply-cache-hints-to-ll.


---
### DEFUN `%KERNEL-LLVM-NAME`
- **Args**: `(SEMANTIC-FUNCTION)`

  > Endeavour 192.  The LLVM function name generate-function-prototype gives an ENTRY POINT.


---
### DEFUN `%COMPUTE-KERNEL-CACHE-HINTS`
- **Args**: `(SEMANTIC-FUNCTION &OPTIONAL MODULE)`

  > Endeavour 192.  The *KERNEL-CACHE-HINT-TABLE* entries for SEMANTIC-FUNCTION (an entry point).  >   >    Physical parameters are the flattened handle fields (INPUT_PTR INPUT_BYTE_SIZE ...); the  >    POINTER field <NAME>_PTR is matched to the declared parameter NAME in  >    *KERNEL-DECLARED-SIGNATURES*, whose types are the declared (alias or raw) specs.  Each semantic  >    parameter's LLVM width is (length (get-expanded-types TYPE MODULE)) -- the same expansion  >    create-llvm-function-type performs -- so the recorded index is the LLVM parameter's position even  >    when struct-typed nodes (implicit scratch tiles) precede it.  Without MODULE every node counts 1.  >   >    Adjoints inherit nothing: in a *_GRAD kernel a parameter P_GRAD whose P is also declared is a  >    gradient (shadow) buffer -- its access pattern is not the forward pass's, so it gets no hint  >    even though it is declared with the same alias type (decision 2026-10-23).


---
### DEFCONSTANT `+210-TENSOR-MAP-BYTES+`

  > Endeavour 210.  sizeof(CUtensorMap): struct { alignas(64) cuuint64_t opaque[16]; }.


---
### DEFCONSTANT `+210-TENSOR-MAP-ALIGN+`

  > Endeavour 210.  alignof(CUtensorMap).


---
### DEFUN `%210-MARK-GRID-CONSTANT-TENSOR-MAPS`
- **Args**: `(FUNC SEMANTIC-FUNCTION MODULE)`

  > Endeavour 210.  On PTX, give every TMA descriptor parameter of the kernel FUNC the by-value  >    __grid_constant__ ABI: `byval([128 x i8]) align 64` on the parameter, and one  >    !nvvm.annotations entry !{ptr @k, !"grid_constant", !{i32 i1, i32 i2 ...}} naming them  >    (1-based parameter positions, as clang emits it).  >   >    A parameter's LLVM position is counted the way %compute-kernel-cache-hints counts it -- each  >    semantic parameter is (length (get-expanded-types TYPE MODULE)) LLVM parameters wide -- and the  >    parameter found there must be a pointer, or this ERRORS: a descriptor marked at the wrong  >    position would be a silently wrong launch ABI.  Not an entry point, or not PTX: nothing.


---
### DEFUN `ENSURE-OPENCL-KERNEL-METADATA-BASE`
- **Args**: `(FUNC SEMANTIC-FUNCTION MODULE)`

  > Marks a function as a SPIR-V/PTX kernel if it's an entry point.  >    Sets the appropriate calling convention (76 for SPIR-V, 71 for PTX).  >    Endeavor 126: also stamps the denormal-fp-math attribute (all functions).  >    Endeavor 152: stamps cluster dimensions on capable PTX entry points, and records  >    the EFFECTIVE extent (warning on degrade) for every entry point on every backend.  >    Endeavour 156: pins the SPIR-V subgroup size to the profile's :simd-width.  >   >    NOTE: Kernel argument metadata (address space, access qualifiers, etc.) is added  >    as text during IR printing for SPIR-V.  >    Endeavour 192: also records the entry point's cache-hint table (*KERNEL-CACHE-HINT-TABLE*),  >    indexed by LLVM parameter position, for the post-opt pass (%apply-cache-hints-to-ll).  >   >    Endeavour 210: ensure-opencl-kernel-metadata (below) runs this, then gives the kernel's TMA  >    descriptor parameters the by-value __grid_constant__ ABI.


---
### DEFUN `ENSURE-OPENCL-KERNEL-METADATA`
- **Args**: `(FUNC SEMANTIC-FUNCTION MODULE)`

  > Endeavour 210 overlay wrapper: the original, then the by-value __grid_constant__ ABI for the  >    kernel's TMA descriptor parameters (%210-mark-grid-constant-tensor-maps).


---
### DEFUN `%CHECK-EXISTING-FUNCTION`
- **Args**: `(EXISTING FN-NAME DI-BUILDER DI-COMPILE-UNIT FUNC
              CRISP-RETURN-TYPE PARAM-NODES LOCATION-MAP FN-LOC MODULE FN-TYPE)`

  > Helper: Handles redefinition or forward declaration of existing functions.


---
### DEFUN `%CREATE-NEW-FUNCTION`
- **Args**: `(FN-NAME FN-TYPE MODULE DI-BUILDER DI-COMPILE-UNIT
              CRISP-RETURN-TYPE PARAM-NODES LOCATION-MAP FN-LOC)`

  > Helper: Creates a new function and its debug info.


---
### DEFUN `GENERATE-FUNCTION-PROTOTYPE`
- **Args**: `(SEMANTIC-FUNCTION MODULE DI-BUILDER DI-COMPILE-UNIT LOCATION-MAP)`

  > Generates the LLVM function prototype and debug info.  >    For PTX entry points, threads IS-ENTRY-POINT and FN-NAME into  >    CREATE-LLVM-FUNCTION-TYPE so shared/local pointer params get demoted  >    to i64 at the kernel boundary, and the post-demotion verifier can  >    error with the kernel name (see header comment).  >    Endeavour 193: a non-entry function that may die gets the trailing die-flag parameter.


---
### DEFPARAMETER `*KERNEL-READONLY-TENSOR-SYMS*`

  > Hash-table set of kernel-param symbols whose indexed loads should be  >    marked with !invariant.load metadata.  Bound by generate-function-body  >    around the body codegen loop; read by the semantic-aref tensor case.  >    NIL means no read-only inference applies (kernel has no &out, or non-  >    kernel function).


---
### DEFUN `%COLLECT-READONLY-TENSOR-PARAM-SYMS`
- **Args**: `(SEMANTIC-FUNCTION)`

  > Looks up SEMANTIC-FUNCTION's high-level (pre-flatten) declared  >    signature in *KERNEL-DECLARED-SIGNATURES* and returns a hash-table  >    of param symbols whose tensor reads can be marked invariant, or NIL  >    if the convention doesn't apply.  >   >    The convention applies iff the kernel's declared params include &OUT.  >    Every param BEFORE the &OUT marker that is also a float or integer  >    tensor goes into the returned set.  >   >    Returns NIL when:  >      - The function isn't a registered kernel (no entry in  >        *KERNEL-DECLARED-SIGNATURES*).  Helper functions, accessors, and  >        internally-generated functions all fall here — safe default.  >      - The declared signature contains no &OUT marker (kernel may write  >        through any param; no read-only inference possible).  >      - No qualifying tensor params remain after filtering.  >   >    Declared signature shape: a list of (PARAM-NAME . TYPE-SPEC) pairs,  >    except &OUT itself which appears as (&OUT . &OUT).


---
### DEFUN `%ATTACH-INVARIANT-LOAD`
- **Args**: `(LOADED-INST MODULE)`

  > Attach `!invariant.load !{}` metadata to the LLVM load instruction  >    LOADED-INST.  The empty MD node is the LLVM convention for the  >    invariant.load assertion.  NVPTX lowers `load` + `!invariant.load`  >    to `ld.global.nc.f32` (texture-cache / non-coherent path).  >   >    Note: LLVMMDNodeInContext2 returns an LLVMMetadataRef; LLVMSetMetadata  >    expects an LLVMValueRef.  We wrap via LLVMMetadataAsValue.


---
### DEFUN `%ARRAY-NODE-READONLY-TENSOR-PARAM-P`
- **Args**: `(ARRAY-NODE)`

  > Returns T if ARRAY-NODE is a direct reference (semantic-var-read)  >    to a symbol in *KERNEL-READONLY-TENSOR-SYMS*: a read-only kernel-param  >    tensor, or (endeavour 186) a let-bound view of one -- see  >    %readonly-syms-after-binding.  Other aliases (function-call results,  >    ...) return NIL — they degrade gracefully to a plain load.


---
### DEFUN `%KERNEL-ENTRY-REASSEMBLY-P`
- **Args**: `(NAME NODE)`

  > Endeavour 186: T if NODE is the kernel-entry reassembly of tensor parameter NAME -- a struct  >    construction that reads NAME's own exploded pointer, the variable NAME_PTR, somewhere in its  >    (possibly nested, possibly cast) field values.  A user's (let ((A ...)) ..) builds no such struct, so it shadows.


---
### DEFUN `%READONLY-SYMS-AFTER-BINDING`
- **Args**: `(SYMS BINDING)`

  > Endeavour 186 (BUG 125): the read-only set SYMS as it stands after the let BINDING (NAME . NODE).  >   >    A view (make-vector / make-matrix / make-tensor / make-cell) only re-describes the bytes of its  >    source, so a view of a read-only tensor is read-only too and its loads earn !invariant.load --  >    before 186 a float4 view of a read-only input loaded with ld.global.v4, not ld.global.nc.v4.  >    A view of such a view chains, because the inner view's name is then in the set; so does a plain  >    alias (let ((v2 v)) ..) of a name in the set.  >   >    Any OTHER binding of a name in the set shadows it, and is removed: the body's reads of that name  >    are no longer reads of the read-only tensor.  SYMS is never mutated (it is the enclosing scope's  >    set); a changed set is a copy, which the caller binds for the let body only.


---
### DEFVAR `*217-RING-COUNTERS*`

  > F-217-2.  Bound per function by generate-function-body: ring symbol -> the i32 alloca holding that  >    ring's committed-not-yet-awaited cp.async group count.


---
### DEFUN `GENERATE-FUNCTION-BODY-BASE`
- **Args**: `(SEMANTIC-FUNCTION FUNC DI-SUBPROGRAM BUILDER MODULE DI-BUILDER
              LOCATION-MAP)`

  > Generates the body of the function.  >    Threads IS-ENTRY-POINT into INITIALIZE-FUNCTION-PARAMETERS so the  >    PTX kernel-entry receive site can inttoptr demoted i64 params back  >    to their original-addrspace pointer.  >    Binds *kernel-readonly-tensor-syms* around the body codegen so the  >    semantic-aref tensor case can attach !invariant.load to direct  >    reads of read-only kernel-param tensors.  >   >    F-217-2: generate-function-body (below) gives each function a fresh ring-counter table.


---
### DEFUN `GENERATE-FUNCTION-BODY`
- **Args**: `(SEMANTIC-FUNCTION FUNC DI-SUBPROGRAM BUILDER MODULE DI-BUILDER
              LOCATION-MAP)`

  > F-217-2 wrapper: a fresh ring-counter table per function, so a counter alloca never outlives its  >    function.  See the original for everything else.


---
### DEFUN `%LOOKUP-FIELD-PHYSICAL-INDEX`
- **Args**: `(STRUCT-DEF FIELD-NAME-STR)`

  > Returns the physical (LLVM struct) index of a field identified by  >    FIELD-NAME-STR, using string-equal so package differences don't matter.  >    Returns NIL if not found.


---
### DEFUN `%TRY-INLINE-STRUCT-ARRAY-FIELD-PTR`
- **Args**: `(ARRAY-NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE
              LOCATION-MAP)`

  > Bypass for array-returning struct field accessors (e.g. extents~, strides~).  >    Resolves type aliases and canonical list types to mangled symbols so that  >    scratch tensors (with def-type alias or with list type) get the same GEP  >    treatment as named tensors.  >   >    Returns a GEP pointer to the array field, or NIL if the pattern is not matched.


---
### DEFUN `GENERATE-LLVM-IR`
- **Args**: `(SEMANTIC-FUNCTION MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT
              LOCATION-MAP)`

  > Top-level function to generate LLVM IR for a given semantic function.  >   >    Endeavour 156: binds *mma-lowering* for the extent of this function's code generation, and  >    resets *xe-native-operand-elem* so an operand kind recorded for one kernel cannot leak into the  >    next.


---
### DEFGENERIC `GENERATE-NODE-IR`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

---
### DEFUN `%GET-DI-LOCATION`
- **Args**: `(NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Helper: Creates and returns a debug location if debug metadata is available.


---
### DEFUN `%ATTACH-DEBUG-LOC`
- **Args**: `(INST NODE MODULE DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Helper: Creates and attaches a debug location to the instruction if metadata is available.  >   >    BUG 033: LLVMInstructionSetDebugLoc is an unchecked unwrap<Instruction>, so INST is  >    verified with LLVMIsAInstruction first.  IRBuilder constant-folds, so a build call over  >    compile-time-constant operands yields a Constant, not an Instruction, and attaching to  >    it is undefined behaviour (a hard memory fault on Windows under --debug).  The  >    DILocation is still created and returned either way.


---
### DEFUN `GENERATE-EXPRESSION-IR`
- **Args**: `(BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE)`

  > Recursively generates IR for a single expression node.


---
### DEFUN `RESOLVE-KEYWORD-CONSTANT`
- **Args**: `(KW)`

  > Resolves a keyword to its integer value by searching all registered enumerations.


---
### DEFUN `%GENERATE-KEYWORD-LITERAL-IR`
- **Args**: `(VALUE)`

  > Helper: Generates IR for keyword/symbol/quote literals.


---
### DEFUN `%GENERATE-CELL-LITERAL-IR`
- **Args**: `(BUILDER MODULE VAR-ENV TYPE-SPEC VALUE)`

  > Helper: Generates IR for cell literals (scratch cells).


---
### DEFUN `%GENERATE-ENUM-LITERAL-IR`
- **Args**: `(BUILDER VALUE LLVM-TYPE)`

  > Helper: Generates IR for enum literals.


---
### DEFUN `%GENERATE-SCALAR-LITERAL-IR`
- **Args**: `(BUILDER VALUE LLVM-TYPE CRISP-TYPE)`

  > Helper: Generates IR for scalar (int/float) literals.


---
### DEFUN `%GENERATE-TENSOR-SCRATCH-LITERAL-IR`
- **Args**: `(BUILDER MODULE VAR-ENV TYPE-SPEC VALUE)`

  > Generates IR for a scratch tensor/vector/matrix literal.  >   >    Unlike scratch cells, scratch tensors use Option B (full SROA): the host  >    passes every field of the tensor record individually (ptr, bytesize, each  >    offset, stride, extent, and length).  The SROA/reconstruction machinery  >    in internal-compile-function therefore delivers a fully-assembled tensor  >    record value into var-env under the unique implicit-arg name.  >   >    All we need to do here is:  >      1. Reconstruct the deterministic unique name (same counter + ordering as Pass 1).  >      2. Look up the tensor alloca in var-env.  >      3. Load and return the tensor value.


---
### DEFUN `GET-TYPE-CAT-SAFE`
- **Args**: `(TYPE-NAME TYPE-OBJ)`

---
### DEFUN `BUILD-CAST-IF-NEEDED`
- **Args**: `(BUILDER MODULE FROM-VAL FROM-TYPE-NAME TO-TYPE-NAME)`

  > Builds LLVM cast instruction if types differ, with alias resolution.  >    MODULE is required to resolve types correctly.  >    Cross-package same-name fix: USHORT2 may be in :crisp-language or :crisp.compiler;  >    treat same symbol-name as no-op cast.


---
### DEFUN `%APPLY-PRECISION-FMF`
- **Args**: `(INST)`

  > Endeavor 126: when *math-precision* is :fast, stamp all fast-math flags on the  >    FP-math instruction INST (guarded by llvm-can-value-use-fast-math-flags). Returns  >    INST so it can wrap a build call inline. No-op under :ieee (plain FP left as-is).  >    Per-instruction FMF is the only path the LLVM->SPIR-V translator honours.


---
### DEFUN `%NATIVE-BUILTIN-MANGLED-NAME`
- **Args**: `(BASE-NAME ARITY)`

  > Itanium-mangled name of an OpenCL native builtin taking ARITY float args.  >    native_sin/1 -> _Z10native_sinf ; native_powr/2 -> _Z11native_powrff.


---
### DEFPARAMETER `*NATIVE-BUILTIN-MANGLED-NAMES*`

  > The mangled OpenCL native builtins Crisp may emit under fast precision on SPV.


---
### DEFUN `%MODULE-USES-NATIVE-BUILTIN-P`
- **Args**: `(MODULE)`

  > T if MODULE declares any OpenCL native_* builtin. Used to decide whether to  >    inject !opencl.ocl.version so the translator recognises the mangled calls.  >    (NB: `return` is shadowed to Crisp's RETURN in :crisp.compiler, so use `some`.)


---
### DEFUN `%MODULE-USES-ASYNC-COPY-BUILTIN-P`
- **Args**: `(MODULE)`

  > Endeavor 136 (SPV): T if MODULE declares the OpenCL async-copy/wait builtins  >    (OpGroupAsyncCopy / OpGroupWaitEvents lowering).  The wait builtin has a single  >    element-type-independent mangled name and every async load-tile is paired with an  >    await, so it is a reliable, cheap indicator.  Like native_*, these are only lowered  >    to opcodes when !opencl.ocl.version metadata is present.


---
### DEFUN `%EMIT-OPENCL-VERSION-METADATA`
- **Args**: `(MODULE)`

  > Endeavor 128: add !opencl.ocl.version / !opencl.spir.version = {2,0} so the  >    LLVM->SPIR-V translator runs OpenCL-builtin recognition and maps native_*  >    mangled calls to native_* OpenCL.std ExtInst. Without this metadata the calls  >    translate to imported OpFunctionCall (unresolved at zeKernelCreate on L0).  >    Endeavor 136 reuses this for the async_work_group_copy / wait_group_events builtins.


---
### DEFUN `%LIBDEVICE-FN-NAME`
- **Args**: `(BASE F32-P)`

  > libdevice symbol for BASE at the given width: __nv_sin -> __nv_sinf (f32) / __nv_sin (f64).


---
### DEFUN `%MATH-CALL-NAME`
- **Args**: `(INTRINSIC-NAME NATIVE-NAME LIBDEVICE-BASE LIBDEVICE-FAST-BASE
              ARITY SIZE)`

  > Select the concrete callee for a math intrinsic given target + precision:  >    - PTX + fast + f32 with a fast libdevice variant -> __nv_fast_*f (Phase 3; the  >      .approx hardware path, ftz driven by the nvvm-reflect-ftz flag);  >    - PTX (ieee / f64 / no fast variant) -> precise libdevice __nv_*f / __nv_* (Phase 4);  >    - SPV + fast + f32 with a native variant -> OpenCL native_* ExtInst (Phase 2);  >    - everything else (SPV ieee, f64, generic) -> the precise llvm.* intrinsic.


---
### DEFUN `%SET-NVVM-REFLECT-FTZ`
- **Args**: `(MODULE FTZ-P)`

  > Set the nvvm-reflect-ftz module flag (Override behavior): 1 = flush-to-zero,  >    0 = preserve. llc's NVPTX NVVMReflect pass reads it to resolve libdevice's  >    __nvvm_reflect("__CUDA_FTZ") calls at codegen time.


---
### DEFUN `%PTX-FINALIZE-LIBDEVICE`
- **Args**: `(MODULE)`

  > PTX finalization for libdevice transcendentals. If the module calls any __nv_*  >    (a transcendental lowered to a libdevice symbol): (1) error if it is still an  >    undefined declaration -- libdevice.10.bc was not linked -- and (2) set the  >    nvvm-reflect-ftz module flag from *denormal-handling*.


---
### DEFUN `%ARITH-CATEGORY`
- **Args**: `(TYPE-NAME)`

  > Category that decides which ARITHMETIC instruction family applies to TYPE-NAME.  >    Scalars: their own crisp-type-category. Device vectors (float4, ushort2, half3 ...): the  >    category of their ELEMENT type, found by stripping the trailing lane count from the name --  >    the registry names every device vector <element><width> and does not record the element  >    category itself (BUG 060). Returns NIL when TYPE-NAME is unknown.


---
### DEFMACRO `DEF-BINARY-OP-CODEGEN`
- **Args**: `(NODE-TYPE INT-INST FLOAT-INST ACCESSOR-PREFIX)`

---
### DEFMACRO `DEF-UNARY-MATH-CODEGEN`
- **Args**: `(NODE-TYPE INTRINSIC-NAME &OPTIONAL NATIVE-NAME LIBDEVICE-BASE
              LIBDEVICE-FAST-BASE)`

  > Codegen for a unary FP math intrinsic. INTRINSIC-NAME is the precise `llvm.*`  >    used under ieee (and for f64 / generic). NATIVE-NAME (SPV fast f32), LIBDEVICE-BASE  >    (PTX) and LIBDEVICE-FAST-BASE (PTX fast f32) select alternate callees; see  >    %math-call-name.


---
### DEFMACRO `DEF-BINARY-MATH-CODEGEN`
- **Args**: `(NODE-TYPE INTRINSIC-NAME &OPTIONAL NATIVE-NAME LIBDEVICE-BASE
              LIBDEVICE-FAST-BASE)`

  > Endeavor 128: codegen for a binary FP math intrinsic (pow, atan2).  >    Endeavour 224: the operand type is looked up by NAME (%224-crisp-type-by-name) -- in a template  >    instance a member's FLOAT can be another package's symbol, and the EQ lookup gave NIL. Precise  >    `llvm.*` under ieee; SPV fast f32 -> NATIVE-NAME (native_powr, base>=0); PTX ->  >    libdevice LIBDEVICE-BASE; PTX fast f32 -> LIBDEVICE-FAST-BASE. See %math-call-name.


---
### DEFUN `%HW-LLVM-INT-TYPE`
- **Args**: `(BITS)`

  > The LLVM integer type of BITS (8/16/32/64) bits.


---
### DEFUN `%HW-INTRINSIC-SUFFIX`
- **Args**: `(CAT BITS LANES BASE-NAME)`

  > LLVM intrinsic overload suffix for an element of CAT/BITS (BASE-NAME tells half from bfloat16),  >    with LANES lanes or NIL: f32, bf16, i8, v4f32, v4i8 ...


---
### DEFUN `%HW-TYPE-SUFFIX`
- **Args**: `(TYPE-NAME)`

  > LLVM intrinsic overload suffix for the Crisp scalar or device-vector TYPE-NAME.


---
### DEFUN `%HW-CALL`
- **Args**: `(BUILDER MODULE NAME RET-TYPE ARGS &OPTIONAL (LABEL hw_tmp))`

  > Declare (once) the function NAME : RET-TYPE(types of ARGS) and build a call to it with ARGS.


---
### DEFUN `%HW-INTRINSIC`
- **Args**: `(BUILDER MODULE BASE TYPE-NAME &REST ARGS)`

  > Call the overloaded intrinsic llvm.BASE.<suffix of TYPE-NAME> (returning TYPE-NAME's LLVM type).


---
### DEFUN `%HW-WIDEN`
- **Args**: `(BUILDER MODULE VALUE FROM-TYPE TO-TYPE)`

  > Widen VALUE from FROM-TYPE to TO-TYPE (same family and lane count): fpext for floats, sext for  >    a signed source, zext for an unsigned source. Identity when the widths match.


---
### DEFUN `%HW-SPLAT`
- **Args**: `(BUILDER ELEM-CONST LANES LLVM-TYPE)`

  > ELEM-CONST as a value of LLVM-TYPE: the constant itself for a scalar (LANES NIL), else a vector  >    with ELEM-CONST in every lane (insert-element on constants folds to a constant vector).


---
### DEFUN `%HW-FLOAT-CONST`
- **Args**: `(BUILDER MODULE TYPE-NAME VALUE)`

  > VALUE as a constant of float scalar/vector TYPE-NAME.


---
### DEFUN `%HW-APPROX-FLAGS`
- **Args**: `(INST)`

  > Stamp the approximate-function fast-math flag on INST (all flags under :fast precision).  >    Endeavour 170: the *-approx ops grant approximation in EVERY precision context. Returns INST.


---
### DEFGENERIC `%HW-LOWER`
- **Args**: `(OP BUILDER MODULE ARG-VALS ARG-TYPES RESULT-TYPE)`

---
### DEFUN `%HW-INT-LLVM-TYPE`
- **Args**: `(BITS LANES)`

  > LLVM integer type of BITS bits, as a LANES-lane vector when LANES is non-NIL.


---
### DEFUN `%HW-INT-CONST`
- **Args**: `(BUILDER BITS LANES VALUE SIGNED-P)`

  > Integer VALUE as a constant of BITS bits (a LANES-lane splat when LANES is non-NIL).


---
### DEFUN `%HW-INT-INTRINSIC`
- **Args**: `(BUILDER MODULE BASE CAT BITS LANES &REST ARGS)`

  > Call the integer intrinsic llvm.<s|u>BASE.<iBITS or vLANESiBITS> (signedness from CAT),  >    returning that integer type. E.g. BASE "min" -> llvm.smin.i32 / llvm.umin.v4i8.


---
### DEFUN `%HW-ABS-DIFF-VALUE`
- **Args**: `(BUILDER MODULE A B A-TYPE)`

  > |a - b| as an unsigned value of A-TYPE's width: max(a,b) - min(a,b) with the signed or unsigned  >    min/max intrinsics (branch-free). The wrapping subtraction is exact because the true difference  >    always fits the unsigned result type.


---
### DEFUN `%HW-VIA-FLOAT`
- **Args**: `(BUILDER MODULE X X-TYPE FN)`

  > Call FN with (value type) of X as a float -- fpext from half / bfloat16 first -- and return FN's  >    result converted back to X-TYPE. Used by the library-routed *-approx ops, whose callees are  >    f32 / f64 only.


---
### DEFUN `%HW-APPROX-TRANSCENDENTAL`
- **Args**: `(BUILDER MODULE X X-TYPE BASE NATIVE LIBDEVICE LIBDEVICE-FAST)`

  > Lower an approximate transcendental (BASE is "sin", "cos" or "log2") of float X.  >    PTX f32 sin/cos: the llvm intrinsic + afn, which llc lowers to the NATIVE sin.approx.f32 /  >    cos.approx.f32 instruction (probed; no libdevice). Everything else: the endeavour-128  >    fast-precision callee (%math-call-name with precision bound to :fast): SPV f32 -> OpenCL  >    native_*, PTX -> libdevice __nv_fast_*f / __nv_*, otherwise the llvm intrinsic. The afn flag is  >    stamped in every case (the op grants approximation in every precision context).


---
### DEFUN `%HW-LOWER-MIN-MAX-3`
- **Args**: `(BUILDER MODULE ARG-VALS TYPE-NAME FLOAT-BASE INT-BASE)`

  > Shared op-min3 / op-max3 lowering: f(f(a, b), c) with minnum/maxnum for floats and  >    smin/umin (smax/umax) for integers.


---
### DEFUN `%185-INT-DIVMOD`
- **Args**: `(BUILDER MODULE MODE A B TYPE-NAME)`

  > Integer division of A by B (both TYPE-NAME) rounded per MODE (:trunc :floor :ceil :round, the  >    last ties-to-even).  Returns (values quotient remainder) with remainder = a - q*b.  >    Branch-free, written as integer arithmetic (sign masks from arithmetic shifts, a borrow bit for  >    the unsigned compare); InstCombine is free to re-form icmp/select from it.  >    OPEN (BUG 120): on the BMG, four of these written INLINE in one kernel and SLP-vectorized at -O3  >    into <4 x i32> / <4 x i1> ran and stored nothing -- the IR and SPIR-V look correct, and the same  >    code through a helper function is right.  Not yet understood.


---
### DEFUN `%185-DIVMOD-HELPER`
- **Args**: `(MODULE MODE TYPE-NAME TWO-VALUES-P)`

  > The internal helper function computing integer division MODE on TYPE-NAME, returning the  >    quotient, or {quotient, remainder} when TWO-VALUES-P.  Created on first use in MODULE:  >    internal linkage, noinline, SPIR_FUNC on SPIR-V.  Its body is %185-int-divmod.


---
### DEFUN `%185-LOWER-DIVMOD`
- **Args**: `(BUILDER MODULE MODE ARG-VALS ARG-TYPES RESULT-TYPE TWO-VALUES-P)`

  > Shared %hw-lower body for the endeavour-185 integer division ops.  :trunc is inline; floor /  >    ceil / round call their helper (BUG 120 workaround, see %185-divmod-helper).


---
### DEFUN `%185-LOWER-FP-TO-INT`
- **Args**: `(BUILDER MODULE BASE ARG-VALS ARG-TYPES RESULT-TYPE)`

  > llvm.BASE (floor / ceil / rint) on the float argument, then fptosi to RESULT-TYPE.


---
### DEFUN `%185-SQRT-CALL`
- **Args**: `(BUILDER MODULE X TYPE-NAME)`

  > sqrt of X (float / double scalar) through the transcendental callee selection: llvm.sqrt under  >    ieee on both backends (NVPTX: sqrt.rn; no libdevice); native_sqrt under fast on SPIR-V; fast  >    flags (afn -> sqrt.approx) under fast on PTX.


---
### DEFUN `%185-HELPER-CALL`
- **Args**: `(BUILDER MODULE NAME RET-TYPE ARG-VALS BODY-FN)`

  > Call the internal helper NAME : RET-TYPE(types of ARG-VALS), creating it in MODULE on first use with a  >    body built by BODY-FN, called as (BODY-FN helper-builder param-values) and returning the value to ret.  >    SPIR_FUNC on SPIR-V; the call site gets the callee's CC.  >   >    Endeavour 200 (BUG 138): the helper is noinline ON SPIR-V ONLY.  The noinline exists for the BMG,  >    which failed zeModuleCreate when these bodies were inlined (BUG 120 family).  On PTX it bought nothing  >    and cost a call per ash / popcount in the hottest loops -- and kept ptxas from fusing (logand (ash w -8)  >    255u) into bfe.u32.  With internal linkage and no noinline, LLVM inlines the helper on PTX.


---
### DEFUN `%185-ASH-BODY`
- **Args**: `(BUILDER MODULE X C X-TYPE)`

  > ash (endeavour 185, D3) of X by C (already X-TYPE).  Branch-free:  >      left  = count >= bits ? 0 : x << count  >      right = x >> min(-count, bits-1)   (ashr: sign fill; lshr for unsigned, and 0 when -count >= bits)  >      ash   = count >= 0 ? left : right


---
### DEFUN `%185-OCL-BUILTIN-NAME`
- **Args**: `(BASE BITS)`

  > The Itanium-mangled OpenCL builtin BASE for a float (32) or double (64) argument: _Z4tanhf.


---
### DEFUN `%185-TRANSCENDENTAL-CALL`
- **Args**: `(BUILDER MODULE X TYPE-NAME BASE)`

  > Call transcendental BASE ("tanh" "erf" "exp2") of X through the target's callee.


---
### DEFUN `%185-FMOD-BODY`
- **Args**: `(BUILDER MODULE X Y TYPE-NAME)`

  > Float mod: r = frem(x, y); r + y when r /= 0 and r, y differ in sign.


---
### DEFUN `%211-SHIFT-ROTATE-BODY`
- **Args**: `(BUILDER MODULE KIND X C X-TYPE)`

  > Endeavour 211: the body of a shift / rotate of X by C (already X-TYPE), KIND one of :shl :shr :rotl  >    :rotr.  The count is taken modulo the width:  >      shifts  -> (and c (bits - 1)) then shl / lshr (unsigned) / ashr (signed).  LLVM drops the and when it  >                 can prove c's range; on PTX the shift is then one instruction.  >      rotates -> llvm.fshl / llvm.fshr (x, x, c), whose count is ALREADY modulo the width by definition;  >                 NVPTX makes a 32-bit one a single shf.l.wrap / shf.r.wrap.


---
### DEFUN `%211-LOWER`
- **Args**: `(KIND BUILDER MODULE ARG-VALS ARG-TYPES)`

  > Endeavour 211: lower shift / rotate KIND through an internal helper __crisp_<kind>_<type> -- noinline  >    on SPIR-V only (the BMG needs it for inline integer bodies, BUG 120 family), inlined on PTX  >    (%185-helper-call).  The count is converted to the operand's type first, as for ash.


---
### DEFUN `%212-PRED-I1`
- **Args**: `(BUILDER PRED)`

  > Endeavour 212: the vote predicate PRED (an LLVM integer value) as an i1, under if's rule: nonzero is  >    true.  An i1 passes through.


---
### DEFUN `%212-VOTE-LOWER`
- **Args**: `(KIND BUILDER MODULE PRED)`

  > Endeavour 212: one warp vote of KIND (:ballot :any :all) on predicate PRED, as ONE hardware op.  >      PTX     llvm.nvvm.vote.{ballot,any,all}.sync with the full member mask -- legal because the analyzer  >              only lets a vote run where every lane of the warp reaches it (as for the shuffles).  >      SPIR-V  __spirv_GroupNonUniformBallot (Subgroup scope; component 0 of its uvec4 holds lanes 0..31)  >              / __spirv_GroupNonUniformAny / __spirv_GroupNonUniformAll.  >    :ballot returns an i32 mask; :any / :all return a 0 / 1 i32 (a Crisp condition, like a comparison).


---
### DEFMACRO `DEF-COMPARISON-CODEGEN`
- **Args**: `(TYPE-NAME INT-PRED FLOAT-PRED ACCESSOR-PREFIX)`

---
### DEFUN `PREPARE-CALL-ARGUMENTS`
- **Args**: `(BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ARG-NODES
              PARAM-TYPES PARAM-COUNT)`

  > Prepares arguments for a function call by generating IR, exploding values, and filling a CFFI array.


---
### DEFMACRO `DEF-CAST-CODEGEN`
- **Args**: `(NODE-TYPE DOCSTRING ARG-ACCESSOR TYPE-ACCESSOR &BODY BODY)`

---
### DEFUN `%193-DIE-RECORD-GLOBAL`
- **Args**: `(MODULE)`

  > Endeavour 193.  The module-scope die record: @__crisp_die_record, [4 x i32] in addrspace(1),  >    zero-initialised, external (Export) linkage so the host can find it by name  >    (zeModuleGetGlobalPointer / cuModuleGetGlobal).  Layout: site_id, group_id, local_id, reserved.


---
### DEFUN `%193-BUILD-BAIL-RETURN`
- **Args**: `(BUILDER)`

  > Endeavour 193.  Returns from the function BUILDER is in with zero of its return type (ret void  >    for a void function or kernel).  The value is never used: every caller bails out after it.


---
### DEFUN `%193-EMIT-DIE`
- **Args**: `(BUILDER MODULE LOCATION &OPTIONAL NODE VAR-ENV DI-BUILDER
              DI-SCOPE LOCATION-MAP INFO)`

  > Endeavour 193.  The die lowering: claim the die record (CAS site id over 0, relaxed); the winner  >    writes its linear group id and local id into words 1 and 2.  Then set this thread's die flag and  >    return.  Code after it goes into a fresh block with no predecessors, as return-from-loop does.  >    INFO, when given, is the site's (MESSAGE FILE LINE); otherwise analysis recorded it.


---
### DEFUN `%193-CHECK-ID-NODES`
- **Args**: `(LOCATION)`

  > Endeavour 193.  The die record's id expressions for a check placed at CODEGEN: analysed on the  >    spot (the builtin analyzers need no environment), as if in a dispatch context.


---
### DEFUN `%HANDLE-DIE-INTRINSIC`
- **Args**: `(BUILDER MODULE)`

  > Endeavour 193.  A failed codegen-placed runtime check: die at the check's site  >    (*193-check-site*, bound by the node being generated).  Was llvm.trap -- a silent no-op on L0.


---
### DEFUN `%193-APPEND-FLAG-PARAM`
- **Args**: `(FN-TYPE)`

  > Endeavour 193.  FN-TYPE with one more parameter at the end: the die flag pointer (ptr, addrspace 0  >    -- the thread's private memory on both backends).


---
### DEFUN `%193-CALL-FLAG-ARG`
- **Args**: `(CALLEE CALLER-FN)`

  > Endeavour 193.  The die flag a call to may-die CALLEE passes.  The caller must itself be  >    may-die (propagation guarantees it); if not, the call graph was incomplete -- fail loudly.


---
### DEFUN `%193-CALL-PASSES-FLAG-P`
- **Args**: `(CALLEE-SYM CALLEE-NAME MODULE PARAM-COUNT)`

  > Endeavour 193.  Does this call pass the die flag?  The callee must be may-die and not foreign,  >    and if it is already in the module its LLVM signature must have the extra parameter -- a  >    function created some other way never gets a mismatched call.


---
### DEFUN `%193-LOG-GLOBAL`
- **Args**: `(MODULE)`

  > Endeavour 193.  @__crisp_log: [4 + C x i32] in addrspace(1), align 16, zero-initialised, Export  >    linkage (the host reads it by name).  Words 0-1 are the 64-bit cursor.


---
### DEFUN `%193-LOG-SLOT`
- **Args**: `(BUILDER VALUE KIND)`

  > Endeavour 193.  VALUE (of decoding KIND) as an i64 log slot: integers sign- or zero-extended,  >    floats by their bits.


---
### DEFUN `%193-EMIT-LOG-MESSAGE`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 193.  Writes one log message: claim 3 + 2N words with an atomic add on the cursor  >    (relaxed; the cursor keeps counting past the end), and write the packet only if it fits.


---
### DEFUN `%193-MODULE-CAN-DIE-P`

  > Endeavour 193.  T when anything in the module may reach a die.


---
### DEFUN `%193-LOAD-DIE-SITE-RELAXED`
- **Args**: `(BUILDER MODULE)`

  > Endeavour 193.  A relaxed atomic load of the die record's site word (non-zero once anyone died).


---
### DEFUN `%BUILD-LLVM-FUNCTION-TYPE`
- **Args**: `(MODULE RETURN-TYPE-NAMES PARAM-TYPES)`

  > Helper: Constructs an llvm-function-type and parameter count from a list of return types and parameter types.


---
### DEFUN `%PROPAGATE-CALLEE-CC-TO-CALL`
- **Args**: `(CALL-INST CALLEE-FN-VAL)`

  > If CALLEE-FN-VAL is a function value, copy its calling convention to  >    CALL-INST.  Safe to call even when callee is an arbitrary SSA value  >    (e.g. a function pointer through generate-node-ir) — we only set CC  >    when we have a concrete LLVM value in hand.


---
### DEFUN `%BUILD-FUNCTION-CALL`
- **Args**: `(BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP NODE SIG
              CALLEE-NAME LLVM-FN-TYPE PARAM-NODES PARAM-COUNT
              RETURN-TYPE-NAMES)`

  > Helper: Builds the actual function call instruction.  >   >    Overlay change: propagate the callee's calling convention onto the  >    resulting call instruction.  Required on SPV builds — see overlay  >    header for the InstCombine UB bug this fix addresses.  >    Endeavour 193: a call to a may-die function passes the die flag as a trailing argument, then  >    loads it and returns from the caller if the callee died.


---
### DEFUN `%GENERATE-LET-BINDING`
- **Args**: `(BINDING BUILDER MODULE LET-ENV DI-BUILDER DI-SCOPE LOCATION-MAP
              MEMOIZED-AGGREGATES)`

  > Helper: Generates IR for a single let binding.  >    Updates let-env with the new binding and returns the alloca.  >    Extended to use llvm-build-extract-element for device-vector aggregates  >    instead of llvm-build-extract-value (which is for struct aggregates only).


---
### DEFUN `TERMINATOR-P`
- **Args**: `(BLOCK)`

  > Checks if a basic block already has a terminator instruction.


---
### DEFUN `%IF-RESULT-LLVM-TYPE`
- **Args**: `(TYPE-SPEC MODULE)`

  > BUG 093.  The LLVM type of an IF's result slot.  An IF whose branches each return MULTIPLE values  >    carries a multi-value type LIST, e.g. (float ulong); crisp-type-to-llvm-type reads that as a  >    single spec and returns only the first type (`float`), so the slot, the merge load and the  >    function's `ret` disagreed with the { float, i64 } the branches built, and llvm-as rejected the  >    module.  A multi-value list gets the aggregate the multi-value `return` itself uses  >    (get-llvm-return-type); every other spec -- a symbol, (int), (tensor ...), (cell ...) -- goes  >    through crisp-type-to-llvm-type exactly as before.  >   >    How a multi-value list is told apart from a compound spec (measured): valid-type-p is T for int,  >    (int), (tensor ...), (vector ...), (cell ...) and NIL for (float ulong), (int int).  So: a list  >    of length > 1 that is NOT itself a valid type, but whose elements all are.


---
### DEFUN `%AREF-CELL-SPEC`
- **Args**: `(ARRAY-TYPE)`

  > ARRAY-TYPE canonicalized for semantic-aref's dispatch: a (CELL ...) / (TENSOR ...) spec, unmangled  >    from a template-struct name where it is one.


---
### DEFUN `%AREF-FIXED-ARRAY-IR`
- **Args**: `(ARRAY-NODE ARRAY-TYPE INDEX-VAL BUILDER MODULE VAR-ENV DI-BUILDER
              DI-SCOPE LOCATION-MAP)`

  > semantic-aref Case 2: an (array T N) fixed-size array -- GEP into its alloca (or an inline struct  >    field, or an inner aref's pointer).  Returns (values loaded nil elem-ptr).


---
### DEFUN `%AREF-TENSOR-IR`
- **Args**: `(ARRAY-NODE CELL-SPEC ELEMENT-TYPE INDEX-VAL BUILDER MODULE
              VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > semantic-aref Case 3: a TENSOR.  The flat element index already folds in offsets and strides; the  >    element pointer is a typed `getelementptr inbounds T, base, index` off the parent storage's base  >    pointer (SROA field 0 of field 0) -- typed, so a constant term of the index folds into the access's  >    immediate offset.  A read of a read-only kernel-parameter tensor gets !invariant.load.  >    Endeavour 217: when ARRAY-NODE addresses a swizzled tile (*217-node-shift*), the byte offset is  >    swizzled first (%217-swizzle-gep).  >    Returns (values loaded nil ptr).


---
### DEFUN `%AREF-CELL-IR`
- **Args**: `(ARRAY-NODE CELL-SPEC ELEMENT-TYPE INDEX-VAL BUILDER MODULE
              VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > semantic-aref Case 1: a CELL.  The element pointer is the parent storage's base pointer plus the  >    cell's byte offset plus index * sizeof.  Returns (values loaded nil ptr).


---
### DEFUN `%DVEC-COERCE-ELEMENT-IR`
- **Args**: `(ELEM-NODE COMP-TYPE COMP-LLVM-TYPE BUILDER MODULE VAR-ENV
              DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Generates the LLVM value for one element of a ##(...) literal.  >    If the element type already matches COMP-TYPE, generates normally.  >    If the element is a plain-int or plain-float constant being coerced to  >    a different integral/float type, produces the correctly-typed constant  >    directly without emitting a conversion instruction.


---
### DEFUN `%MV-BUILD-CONST-I64-ARRAY`
- **Args**: `(BUILDER RANK VALUES)`

  > Build an LLVM [rank x i64] constant array from a list of integers.  >    If VALUES is shorter than rank, remaining slots are filled with 0.


---
### DEFUN `%MV-BUILD-ZERO-I64-ARRAY`
- **Args**: `(RANK)`

  > Build a constant all-zero [rank x i64] array.


---
### DEFUN `%MV-BUMP-PTR`
- **Args**: `(BUILDER BASE-PTR OFFSET-BYTES ADDR-SPACE)`

  > GEP base-ptr by offset-bytes (an i64 LLVM value).  >    Returns the new ptr in the same address space.


---
### DEFUN `%MV-BUILD-STORAGE`
- **Args**: `(BUILDER MODULE ADDR-SPACE SRC-PARENT NEW-PTR NEW-BYTESIZE)`

  > Build a new STORAGE_{addr} struct value from ptr and bytesize.


---
### DEFUN `%MV-EMIT-BOUNDS-CHECK`
- **Args**: `(BUILDER MODULE RANK EXPLICIT-LEN OFFSET-ELEMS OFFSET-BYTES
              ELEM-SIZE SRC-BYTESIZE)`

  > --runtime-checks: trap unless offset_bytes + view_bytes <= the source's byte size.  >    view_bytes = len_elems * sizeof(elem): 1 element for make-cell, the explicit length when given,  >    else 1 (an auto-length view only has to fit its offset).


---
### DEFUN `%MV-CELL-VALUE`
- **Args**: `(BUILDER MODULE ADDR-SPACE SRC-PARENT SRC-PTR SRC-BYTESIZE
              OFFSET-ELEMS ELEM-SIZE RESULT-UNDEF)`

  > make-cell (rank 0): { STORAGE, byte-offset-i64 } -- the SOURCE's storage, unbumped, and the offset in  >    bytes.


---
### DEFUN `%MV-TENSOR-VALUE`
- **Args**: `(BUILDER RANK STRIDES EXTENTS EXPLICIT-LEN NEW-BYTESIZE ELEM-SIZE
              RESULT-UNDEF NEW-STORAGE)`

  > make-vector / -matrix / -tensor (rank >= 1): { STORAGE, offsets (zero), strides, extents, length },  >    strides row-major unless given, length explicit or bytes / sizeof(elem).


---
### DEFUN `%184-DEVICE-SYNC-SCOPE`
- **Args**: `(MODULE)`

  > The sync-scope ID of "device" in MODULE's context -- the scope every Crisp atomic uses (184).  >    DEVICE is the floor, not a preference: fence-fence synchronisation with a relaxed atomic needs the  >    atomic's scope to include the fences' (mem-fence is device scope on both backends).  Spelled  >    "device" because both NVPTX and llvm-spirv honour it; llvm-spirv silently turns "agent" into  >    CrossDevice.


---
### DEFUN `%195-ATOMIC-ALIGNMENT`
- **Args**: `(ELEM-TYPE)`

  > Endeavour 195.  The byte alignment of an atomic access to an ELEM-TYPE element (its own size).  LLVM  >    requires an explicit alignment on every atomic load and store.


---
### DEFUN `%195-MAKE-RELAXED-DEVICE`
- **Args**: `(INST MODULE ELEM-TYPE)`

  > Endeavour 195.  Turn the plain load / store INST into an atomic one: monotonic (relaxed) at the  >    "device" sync scope -- the 184 rule -- aligned to its own size.


---
### DEFUN `%195-BUILD-ATOMIC-LOAD`
- **Args**: `(BUILDER MODULE PTR LLVM-TYPE ELEM-TYPE)`

  > Endeavour 195.  `load atomic LLVM-TYPE, PTR syncscope("device") monotonic` -- atomic-load.


---
### DEFUN `%195-BUILD-ATOMIC-STORE`
- **Args**: `(BUILDER MODULE PTR VAL ELEM-TYPE)`

  > Endeavour 195.  `store atomic VAL, PTR syncscope("device") monotonic` -- atomic-store!.


---
### DEFUN `%SV-TO-I64`
- **Args**: `(BUILDER VAL)`

  > Sign-extends VAL to i64 if smaller than 64 bits; returns as-is if already i64.  >    Avoids the invalid sext-to-same-width LLVM instruction.


---
### DEFUN `%SPIRV-GET-OR-CREATE-FN`
- **Args**: `(MODULE FN-NAME LLVM-RET-TYPE PARAM-TYPES PARAM-COUNT)`

  > Gets or creates an LLVM function declaration in MODULE.


---
### DEFUN `%CALL-SPIRV-VEC3-BUILTIN`
- **Args**: `(BUILDER MODULE SPIRV-NAME)`

  > Emits a load from @__spirv_BuiltIn<SPIRV-NAME> addrspace(1) global with zeroinitializer.  >    The LLVM-SPIRV translator maps addrspace(1) globals named __spirv_BuiltIn* to SPIR-V  >    OpVariable BuiltIn decorations.  Using a zeroinitializer (CommonLinkage) suppresses the  >    import linkage that an external declaration generates, preventing the  >    ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED error from Level Zero at runtime.


---
### DEFUN `%CALL-SPIRV-UINT-BUILTIN`
- **Args**: `(BUILDER MODULE SPIRV-NAME)`

  > Emits a call to @__spirv_BuiltIn<SPIRV-NAME>() returning i32 (uint).


---
### DEFUN `%EXTRACT-VEC3-I64`
- **Args**: `(BUILDER VEC-VAL DIM NAME-SUFFIX)`

  > Extracts element at DIM (0/1/2) from a <3 x i64> LLVM value.


---
### DEFUN `%GEN-PRODUCT-OF-VEC3`
- **Args**: `(BUILDER MODULE SPIRV-NAME RESULT-NAME)`

  > Computes x*y*z for the <3 x i64> builtin named SPIRV-NAME.  >    Backend-aware: uses %get-builtin-vec3 for PTX dispatch.


---
### DEFUN `%GEN-FLAT-LINEAR-ID-FROM-VECS`
- **Args**: `(BUILDER LID-VEC LWS-VEC NAME)`

  > Synthesizes z*lws.y*lws.x + y*lws.x + x from two <3 x i64> values.


---
### DEFUN `%GEN-LOCAL-LINEAR-ID`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes get-local-linear-id: z*lws.y*lws.x + y*lws.x + x.  >    Backend-aware: uses %get-builtin-vec3 for PTX dispatch.


---
### DEFUN `%GEN-GLOBAL-LINEAR-ID`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes get-global-linear-id: flat_wg * lws_total + flat_lid.  >    Backend-aware: uses %get-builtin-vec3 for PTX dispatch.


---
### DEFUN `%GEN-SPIRV-WARP-BARRIER`
- **Args**: `(BUILDER MODULE)`

  > Emits @__spirv_ControlBarrier(i32 3, i32 3, i32 264).  >    Scope=Subgroup(3) MemScope=Subgroup(3) Semantics=AcquireRelease(8)|WorkgroupMemory(256).  >    BUG 210: the declaration is convergent (%mark-function-convergent).


---
### DEFUN `%GEN-SPIRV-CONTROL-BARRIER`
- **Args**: `(BUILDER MODULE)`

  > Emits @__spirv_ControlBarrier(i32 2, i32 2, i32 264).  >    Scope=Workgroup(2) MemScope=Workgroup(2) Semantics=AcquireRelease(8)|WorkgroupMemory(256).  >    BUG 210: the declaration is convergent (%mark-function-convergent).


---
### DEFUN `%GEN-SPIRV-MEMORY-BARRIER`
- **Args**: `(BUILDER MODULE)`

  > Emits @__spirv_MemoryBarrier(i32 1, i32 520).  >    MemScope=CrossWorkgroup(1) Semantics=AcquireRelease(8)|CrossWorkgroupMemory(512).


---
### DEFUN `%CALL-SPIRV-UINT-GLOBAL-BUILTIN`
- **Args**: `(BUILDER MODULE SPIRV-NAME)`

  > Loads from an addrspace(1) i32 global @__spirv_BuiltIn<SPIRV-NAME>.


---
### DEFUN `%PTX-SYNTHESIZE-GLOBAL-ID-VEC3`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes GlobalInvocationId = ctaid * ntid + tid as a <3 x i64>.


---
### DEFUN `%PTX-SYNTHESIZE-GLOBAL-SIZE-VEC3`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes GlobalSize = nctaid * ntid as a <3 x i64>.


---
### DEFUN `%PTX-ZERO-VEC3`
- **Args**: `(BUILDER MODULE)`

  > Returns a <3 x i64> of all zeros (PTX has no GlobalOffset).


---
### DEFUN `%GET-BUILTIN-VEC3`
- **Args**: `(BUILDER MODULE SPIRV-NAME)`

  > Backend-aware vec3 builtin read.  On SPV, delegates to  >    %call-spirv-vec3-builtin.  On PTX, maps SPV names to NVVM  >    special-register intrinsics or synthesizes the value from  >    component registers.


---
### DEFUN `%PTX-SYNCWARP`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.bar.warp.sync(i32) - PTX bar.warp.sync 0xFFFFFFFF.


---
### DEFUN `%PTX-BARRIER`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.barrier0() — PTX bar.sync 0 (workgroup barrier).


---
### DEFUN `%PTX-MEMBAR-CTA`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.membar.cta() — PTX membar.cta (workgroup memory fence).


---
### DEFUN `%PTX-READ-SREG-SCALAR`
- **Args**: `(BUILDER MODULE SREG-BASE DIM)`

  > Reads @llvm.nvvm.read.ptx.sreg.<SREG-BASE>.<X|Y|Z> and zext-promotes  >    the i32 result to i64 (Crisp's ulong contract).  >    SREG-BASE: "tid" / "ntid" / "ctaid" / "nctaid".  >    DIM: 0=x, 1=y, 2=z.


---
### DEFUN `%PTX-READ-SREG-VEC3`
- **Args**: `(BUILDER MODULE SREG-BASE)`

  > Builds a <3 x i64> vector from x/y/z reads of the NVPTX special  >    register family SREG-BASE.  Mirrors the shape of %call-spirv-vec3-builtin  >    so the rest of the gpu-builtin codegen can treat both backends  >    uniformly.


---
### DEFUN `%PTX-READ-WARP-SREG`
- **Args**: `(BUILDER MODULE SREG-NAME)`

  > Reads a single NVPTX warp special register (warpid, laneid) as i32.  >    Unlike %ptx-read-sreg-scalar which zext's to i64, this returns i32  >    to match the SPV uint convention used by warp builtins.


---
### DEFUN `%PTX-SYNTHESIZE-WARP-COUNT`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes warp count per block: ceil(ntid.x * ntid.y * ntid.z / 32).  >    Returns i32 to match SPV uint convention.


---
### DEFUN `%PTX-SYNTHESIZE-WARP-ID`
- **Args**: `(BUILDER MODULE)`

  > Synthesizes the STABLE block-local warp index on PTX: local-linear-id / 32.  Endeavor 139  >    FIX: warp-id previously read %warpid, the volatile PHYSICAL-SM warp register the PTX ISA warns  >    'may change during execution ... should not be used for work scheduling'.  Warp specialization  >    IS work scheduling and needs a stable per-block index — which is exactly SPV's SubgroupId.  >    local-linear-id is %tid-derived and stable; /32 gives the block-local warp index.  i32 (uint).


---
### DEFUN `%194-WORKGROUP-SLOT`
- **Args**: `(MODULE LLVM-TYPE)`

  > Endeavour 194 (F7): a fresh workgroup-memory (addrspace 3) global of LLVM-TYPE for one  >    to-workgroup-uniform site -- `.shared` on PTX, a Workgroup OpVariable on SPIR-V.  Internal and undef:  >    workgroup memory has no initializer on either target, and the slot is always written before it is read.


---
### DEFUN `%194-WORKGROUP-BARRIER`
- **Args**: `(BUILDER MODULE)`

  > Endeavour 194: a workgroup barrier on the current target.


---
### DEFPARAMETER `*STREAM-UNROLL-MAX-FACTOR*`

  > Endeavour 180.  The largest factor the stream default picks.  Probe 1 measured up to x8; a  >    1-byte element would otherwise ask for x16, which no probe has run.


---
### DEFUN `%EFFECTIVE-LOOP-UNROLL`
- **Args**: `(SPEC)`

  > Endeavour 180.  What the codegen emits for a loop's unroll SPEC on the current *target-backend*:  >    (values :count N), (values :full), (values :disable), or NIL for no metadata.  An explicit  >    request is emitted as written on every target; the stream default, (:stream BYTES), is a factor  >    only where the active hardware profile's :stream-bytes-in-flight gives a budget (182; 180 kept it in  >    a per-target constant) and the factor is above 1.


---
### DEFUN `%ATTACH-LOOP-UNROLL-METADATA`
- **Args**: `(LATCH-BR MODULE SPEC)`

  > Endeavour 180.  Attaches !llvm.loop to LATCH-BR, a loop's back-edge branch, for the unroll SPEC  >    (see %effective-loop-unroll).  The loop ID is LLVM's distinct, self-referential node:  >      !L = distinct !{!L, !P}     !P = !{!"llvm.loop.unroll.count", i32 N}   (or .full / .disable)  >    LLVM-C cannot create a distinct node directly, so operand 0 starts as a temporary placeholder  >    that is then replaced with the node itself -- which LLVM turns into a distinct node.  Returns  >    LATCH-BR.


---
### DEFUN `%LOOP-VARIANT-COERCE`
- **Args**: `(BUILDER VALUE LLVM-TYPE)`

  > Zero-extends or truncates the unsigned integer VALUE to LLVM-TYPE (the loop variable's type).


---
### DEFVAR `*LOOP-EXIT-TARGETS*`

  > Endeavour 184: a stack of one-element boxes, one per dotimes-family loop being generated, innermost  >    first.  The first (return-from-loop) in a loop creates that loop's early-exit block and stores it  >    in the box; the loop's :around method then branches that block to the loop's exit.


---
### DEFUN `%184-CALL-WITH-LOOP-EXIT-TARGET`
- **Args**: `(BUILDER THUNK)`

  > Endeavour 184: generates a dotimes-family loop by calling THUNK with a fresh box pushed on  >    *loop-exit-targets*.  If the body used (return-from-loop), the box holds the early-exit block;  >    once the loop is generated -- the builder then sits at the loop's exit block -- that block is  >    branched to the exit.  Returns THUNK's values.


---
### DEFUN `%GEN-NVVM-CP-ASYNC-ELEM`
- **Args**: `(BUILDER MODULE DST-PTR SRC-PTR ELEM-BYTES)`

  > Emits @llvm.nvvm.cp.async.ca.shared.global.{4|8|16}(dst, src).  >    ELEM-BYTES picks the right intrinsic variant.


---
### DEFUN `%GEN-NVVM-CP-ASYNC-COMMIT-GROUP`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.cp.async.commit.group() — closes the current async-copy group  >    (the canonical Ampere cp.async idiom; no mbarrier object required).


---
### DEFUN `%GEN-NVVM-CP-ASYNC-WAIT-GROUP`
- **Args**: `(BUILDER MODULE N)`

  > Emits @llvm.nvvm.cp.async.wait.group(i32 N) — blocks until all but the N most  >    recent async-copy groups have completed.  N=0 waits for every committed group.


---
### DEFUN `%GEN-NVVM-MBARRIER-INIT-SHARED`
- **Args**: `(BUILDER MODULE MBARRIER-PTR COUNT-VAL)`

  > Emits @llvm.nvvm.mbarrier.init.shared(ptr addrspace(3), i32 count).


---
### DEFUN `%GEN-NVVM-CP-ASYNC-MBARRIER-ARRIVE-NOINC-SHARED`
- **Args**: `(BUILDER MODULE MBARRIER-PTR)`

  > Emits @llvm.nvvm.cp.async.mbarrier.arrive.noinc.shared(ptr addrspace(3)).


---
### DEFUN `%GEN-NVVM-MBARRIER-ARRIVE-SHARED`
- **Args**: `(BUILDER MODULE MBARRIER-PTR)`

  > Emits @llvm.nvvm.mbarrier.arrive.shared(ptr addrspace(3)) -> i64 state.


---
### DEFVAR `*TMA-MBAR-COUNTER*`

  > Monotonic id source for unique __crisp_mbar_N shared globals (Endeavor 137 TMA).


---
### DEFUN `%COERCE-TO-I32`
- **Args**: `(BUILDER VAL)`

  > Coerces an integer VAL to i32 for a TMA tile-box coordinate: trunc if wider, zext if  >    narrower (coords are non-negative), pass-through if already i32.


---
### DEFUN `%COERCE-TO-I64`
- **Args**: `(BUILDER VAL)`

  > Coerces an integer VAL to i64 (Endeavor 138: a runtime make-view element offset, which is  >    multiplied by the element size to bump the pointer): zext if narrower (offsets are  >    non-negative), trunc if wider, pass-through if already i64.


---
### DEFUN `%GEN-NVVM-TMA-BULK-TENSOR-G2S-2D-BASE`
- **Args**: `(BUILDER MODULE DST-SMEM-PTR MBAR-PTR TENSORMAP-PTR COORD0 COORD1
              &OPTIONAL (MCAST-MASK 0) (MCAST-P NIL))`

  > Emits @llvm.nvvm.cp.async.bulk.tensor.g2s.tile.2d(dst_smem, mbar, tensormap, x, y, mcast,  >    cachehint, flag_mcast, flag_cachehint).  >   >    Endeavor 152: the intrinsic ALREADY carried the multicast operands -- an i16 destination  >    mask and an i1 enable flag -- which Endeavor 137 passed as immarg 0.  Multicast is therefore  >    plumbing those two, not a new instruction: with the flag set the emitted PTX gains  >    `.multicast::cluster` and the ctaMask operand.  >   >    Endeavour 198: %gen-nvvm-tma-bulk-tensor-g2s-2d (below) issues one of these per box.


---
### DEFUN `%GEN-NVVM-TMA-BULK-TENSOR-G2S-2D`
- **Args**: `(BUILDER MODULE DST-SMEM-PTR MBAR-PTR TENSORMAP-PTR COORD0 COORD1
              &OPTIONAL (MCAST-MASK 0) (MCAST-P NIL))`

  > Emits @llvm.nvvm.cp.async.bulk.tensor.g2s.tile.2d (see the original).  >    Endeavour 198: under *198-current-tma-split*, C copies -- box j to DST + j*BOX-BYTES at x COORD0 +  >    j*INNER.  All C land on the same mbarrier, whose expect_tx already counts the whole tile.


---
### DEFUN `%GEN-NVVM-TMA-MBAR-GLOBAL`
- **Args**: `(MODULE &OPTIONAL (COUNT 1))`

  > Creates a fresh per-CTA SLM mbarrier object: a module-level addrspace(3) global with an undef  >    initializer (shared memory is not statically initialized).  Returns the global value (a ptr  >    addrspace(3) to the FIRST mbarrier).  Endeavor 137: the mbarrier is a plain shared global, so  >    it needs none of the CUtensorMap implicit-arg machinery (that is for the descriptor).  >    Endeavor 138: COUNT > 1 allocates a [COUNT x i64] RING of mbarriers — a single barrier is just  >    a ring of 1, and (ring-get r i) is (base + i*8).


---
### DEFUN `%GEN-NVVM-MBAR-SLOT-PTR`
- **Args**: `(BUILDER MBAR-BASE I)`

  > Address of mbarrier slot I within an mbarrier ring (i8-indexed: each mbarrier is 8 bytes).


---
### DEFUN `%BUILD-INLINE-ASM-CALL`
- **Args**: `(BUILDER RET-TYPE PARAM-TYPES ARG-VALS ASM-STR CONSTRAINTS)`

  > Builds a call to an inline-asm value (Endeavor 137 TMA).  RET-TYPE is the llvm result type  >    (void for a statement).  PARAM-TYPES / ARG-VALS are parallel lists of llvm types / values.  >    ASM-STR uses $0.. operand placeholders (output constraints first).  Always side-effecting  >    (these are barrier/DMA ops), ATT dialect (0).


---
### DEFUN `%GEN-NVVM-FENCE-PROXY-ASYNC-SHARED`
- **Args**: `(BUILDER)`

  > Inline PTX: fence.proxy.async.shared::cta;  Makes the mbarrier.init visible to the async  >    (TMA) proxy before the bulk copy is issued.  Emitted by the leader thread after init.


---
### DEFUN `%GEN-NVVM-FENCE-ACQ-REL`
- **Args**: `(BUILDER SCOPE)`

  > Inline PTX: fence.acq_rel.<SCOPE>;  SCOPE is "cta" or "cluster".  Endeavour 209 (F-209-4):  >    emitted by EVERY lane before a leader-only mbarrier.arrive, so that all the lanes' prior  >    shared-memory reads are ordered before the release.  A one-lane arrive releases only that lane's  >    own accesses; without this the producer's next TMA could land under the other 31 lanes' loads  >    (H100 metal, chapter 6 f64: 0.1-0.25% of C wrong; fixed by exactly this fence, -4% speed).  >    The ~{memory} clobber keeps LLVM from moving loads or stores across it.


---
### DEFUN `%GEN-NVVM-MBARRIER-ARRIVE-EXPECT-TX`
- **Args**: `(BUILDER MBAR-ADDR-I32 TX-BYTES-I32)`

  > Inline PTX: mbarrier.arrive.expect_tx.shared::cta.b64 _, [bar], tx;  Announces the expected  >    transaction byte count for the bulk copy that follows.  MBAR-ADDR-I32 is the 32-bit shared  >    address of the mbarrier (ptrtoint of the addrspace(3) ptr); leader-only.


---
### DEFUN `%GEN-NVVM-MBARRIER-TRY-WAIT-PARITY`
- **Args**: `(BUILDER MBAR-ADDR-I32 PHASE-I32)`

  > Inline PTX: try_wait.parity -> i32 (1 if the barrier's phase flipped, else 0).  Wrapped so  >    the caller can spin in an LLVM loop (no label in the asm).  >    Endeavour 193: in a module that can die, each spin also checks the die record.  A may-die waiter  >    unwinds (flag + return); any other waiter leaves the wait (returns 1).  A dead producer would  >    otherwise hang its consumers (H100 probe, put_temp_files_here/logging-probes/FINDINGS.md).


---
### DEFUN `%197-AREF-ELEMENT-POINTER`
- **Args**: `(AREF-NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP
              WHAT)`

  > Endeavour 197.  The element address of an aref node: its third return value (the loaded r-value  >    is dead and opt removes it -- the %cp-async-copy-elem idiom).


---
### DEFUN `%199-ASM`
- **Args**: `(BUILDER ARG-TYPES ARGS ASM CONSTRAINTS)`

  > Endeavour 199.  A void, side-effecting inline-PTX statement; a memory clobber is always added (these  >    write or order shared memory LLVM cannot see).


---
### DEFUN `%199-LINEAR-TID`
- **Args**: `(BUILDER MODULE ONE-D-P)`

  > Endeavour 199.  The thread's linear index in its block: tid.x, or x + ntid.x * (y + ntid.y * z).


---
### DEFUN `%199-STAGE-BASE-I32`
- **Args**: `(BUILDER VAR-ENV NODE)`

  > Endeavour 199.  The staging buffer's shared address (i32) from its implicit scratch record: the  >    record's first field, descended through nested structs (the storage handle) to the data pointer.


---
### DEFUN `%210-TENSOR-MAP-SPEC-P`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 210.  True when TYPE-SPEC is a CUDA TMA descriptor type, (TENSOR-MAP SRC).


---
### DEFUN `%TMA-LOOKUP-DESCRIPTOR-PTR`
- **Args**: `(BUILDER VAR-ENV SRC-NAME GLOB-PTR-TYPE)`

  > Endeavor 137 Phase 2b: reconstruct the CUtensorMap descriptor implicit-arg name  >    (SRC_TENSORMAP_FROM_FN -- the same deterministic name the scan pass registered) and LOAD the  >    descriptor pointer from its var-env slot (implicit params are alloca'd like every param).  >    Returns the ptr or NIL if absent (no src symbol / not registered), so the caller falls back to  >    the Phase-2a stand-in.  >   >    Endeavour 210: the descriptor is a GENERIC pointer (the __grid_constant__ parameter's address),  >    so it is loaded as addrspace 0 whatever GLOB-PTR-TYPE the caller passes -- loading it as  >    addrspace 1 would reinterpret a param-space address as a global one.  The callers' addrspace  >    casts to generic are then no-ops (LLVM returns the value unchanged).  GLOB-PTR-TYPE is kept for  >    the callers and ignored.


---
### DEFUN `%GEN-NVVM-READ-TID-X`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.tid.x() → i32 (per-thread tid in X).


---
### DEFUN `%GEN-NVVM-READ-TID-Y`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.tid.y() → i32.


---
### DEFUN `%GEN-NVVM-READ-TID-Z`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.tid.z() → i32.


---
### DEFUN `%GEN-NVVM-READ-NTID-X`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.ntid.x() → i32.


---
### DEFUN `%GEN-NVVM-READ-NTID-Y`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.ntid.y() → i32.


---
### DEFUN `%GEN-NVVM-READ-NTID-Z`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.read.ptx.sreg.ntid.z() → i32.


---
### DEFUN `%VECTOR-ELEM-TYPE`
- **Args**: `(TILE-TYPE-SPEC)`

  > Returns the element type symbol from a (vector ELEM ...) or (tensor  >    ELEM ...) type spec, walking through aliases.


---
### DEFUN `%SPIRV-EVENT-TYPE`
- **Args**: `(MODULE)`

  > The target("spirv.Event") LLVM type — the OpTypeEvent used by OpGroupAsyncCopy.


---
### DEFUN `%SPIRV-MANGLE-ELEM`
- **Args**: `(ELEM-TYPE)`

  > Itanium single-char mangle for the element type in the async_work_group_copy name.


---
### DEFUN `%GEN-SPIRV-ASYNC-WORK-GROUP-COPY`
- **Args**: `(BUILDER MODULE DST-AS3 SRC-AS1 NUM-I64 EVENT-IN ELEM-TYPE)`

  > Emit %e = call async_work_group_copy(dst, src, num, event-in) -> spirv.Event.  >    Mangling mirrors clang so llvm-spirv lowers it to OpGroupAsyncCopy.


---
### DEFUN `%GEN-SPIRV-WAIT-GROUP-EVENTS`
- **Args**: `(BUILDER MODULE EVENTS-AS4-PTR)`

  > Emit call wait_group_events(1, events) -> void.  Lowers to OpGroupWaitEvents.


---
### DEFUN `%217-RING-COUNTER`
- **Args**: `(BUILDER RING)`

  > F-217-2: the i32 alloca counting RING's committed-not-yet-awaited groups in the current function --  >    created on first use at the top of the entry block and zeroed there (mem2reg makes it a register).


---
### DEFUN `%217-EMIT-COUNTED-WAIT`
- **Args**: `(BUILDER MODULE RING ARRIVALS DEPTH)`

  > F-217-2: the count-correct await.  NEWER = pending - ARRIVALS is how many of RING's groups were committed  >    after the stage being awaited; wait for the largest multiple of ARRIVALS, at most DEPTH, not above NEWER  >    (wait_group takes an immediate, hence the compare chain: DEPTH, DEPTH - ARRIVALS, ..., then 0).  The  >    stage is then retired: pending = max(NEWER, 0).


---
### DEFVAR `*198-CURRENT-TMA-SPLIT*`

  > Endeavour 198.  Bound by the :around method on semantic-nvvm-tma-tile-copy to that node's split  >    plist, read by %gen-nvvm-tma-bulk-tensor-g2s-2d.


---
### DEFUN `%156-AWAIT-SLOT`
- **Args**: `(BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP BARRIER-I
              BASE-NODE)`

  > BUG 156: the i32 slot index of a ring await.  BARRIER-I is the slot's mbarrier address (i64, which  >    ring-get built as base + slot*8); BASE-NODE is the ring's analyzed base, or NIL for a plain  >    (non-ring) barrier, whose slot is 0.


---
### DEFUN `%COOP-TYPE`
- **Args**: `(ELEM-LLVM ROWS COLS USE)`

  > Dispatches to %coop-type-impl on the active lowering.  Kept as a plain function with its  >    original signature so no call site changes.


---
### DEFUN `%COOP-CALL`
- **Args**: `(BUILDER MODULE NAME RET-TYPE PARAM-TYPES ARG-VALS)`

  > Declare (once) NAME : RET-TYPE(PARAM-TYPES…) and build a call with ARG-VALS.


---
### DEFUN `%COOP-PTR-TYPE`
- **Args**: `(&OPTIONAL (AS 1))`

  > ptr addrspace(AS) — memory pointer for coop load/store (global=1, SLM/local=3).


---
### DEFUN `%PTR-AS`
- **Args**: `(PTR-VAL)`

  > The address space of a pointer VALUE (global=1, SLM=3).


---
### DEFUN `%COOP-TENSOR-PTR+STRIDE`
- **Args**: `(BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)`

  > Dispatches to %coop-tensor-ptr+stride-impl on the active lowering.  Kept as a plain function with its  >    original signature so no call site changes.


---
### DEFUN `%COOP-STORE`
- **Args**: `(BUILDER MODULE TENSOR-VAL MATRIX-VAL OROW OCOL ELEM-LLVM ROWS
              COLS USE LAYOUT)`

  > Dispatches to %coop-store-impl on the active lowering.


---
### DEFUN `%COOP-LOAD`
- **Args**: `(BUILDER MODULE TENSOR-VAL OROW OCOL ELEM-LLVM ROWS COLS USE
              LAYOUT)`

  > Dispatches to %coop-load-impl on the active lowering.


---
### DEFUN `%BLOCK-PREFETCH`
- **Args**: `(BUILDER MODULE PTR STRIDE-VAL ROWS COLS &OPTIONAL (ELEM-BYTES 4))`

  > Endeavor 142 (Phase B): emit Subgroup2DBlockPrefetchINTEL for an f32 ROWS x COLS block whose  >    element origin is PTR (addrspace(1)), STRIDE-VAL the i64 leading dim in elements.  A fire-and-forget  >    L1 cache hint — no result, never changes data (so it can be interleaved freely into the K-loop).  >    ABI (verified against llvm-spirv --spirv-ext=+SPV_INTEL_2d_block_io -> OpSubgroup2DBlockPrefetchINTEL):  >      void __spirv_Subgroup2DBlockPrefetchINTEL(i32 ElementSize, i32 BlockWidth, i32 BlockHeight,  >        i32 BlockCount, ptr addrspace(N) SrcBase, i32 MemWidth, i32 MemHeight, i32 MemPitch, <2 x i32> Coord)  >    The surface is described AS the block itself (origin PTR, MemW/H = block, Coord = <0,0>); the driver  >    only needs a valid region to warm — the operand values are perf hints, not correctness.


---
### DEFUN `%COOP-FILL`
- **Args**: `(BUILDER MODULE INIT-VAL ELEM-LLVM ROWS COLS USE)`

  > Dispatches to %coop-fill-impl on the active lowering.  Kept as a plain function with its  >    original signature so no call site changes.


---
### DEFUN `%COOP-VAR-STORAGE`
- **Args**: `(NODE NAME VAR-ENV)`

  > The storage (alloca) of variable NAME in VAR-ENV, for a cooperative-matrix map; refuses when absent.


---
### DEFUN `%COOP-EMIT-MAP-LOOP`
- **Args**: `(NODE BUILDER MODULE ROWS COLS USE PRIMARY-PTR PER-ELEM)`

  > Emits a loop over every element of the cooperative matrix stored at PRIMARY-PTR, calling PER-ELEM  >    with the element index (i64) inside the body.  Endeavour 155: the map loops extract SCALAR elements  >    into f32 allocas (cm_elem / cm_prm / cm_adj), so a 16-bit matrix is refused rather than  >    miscompiled.  Returns (values nil nil).


---
### DEFUN `%COOP-MAP-IR`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ROWS
              COLS USE)`

  > :map -- rewrite every element of the target matrix in place: bind the element to the map's temp and  >    store back the value of the body.


---
### DEFUN `%COOP-MAP2-IR`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP ROWS
              COLS USE)`

  > :map2 -- the two-matrix map (adjoint, primal): bind both elements to the map's temps and store the  >    body's value back into the adjoint matrix.


---
### DEFUN `%LLVM-FLOAT-WIDTH`
- **Args**: `(TY)`

  > Bit width of an LLVM floating-point type, or NIL if TY is not one of the four Crisp knows.  >    HALF and BFLOAT16 are both 16 bits and are DIFFERENT types — same width, not interchangeable.


---
### DEFUN `%COOP-NODE-ELEM`
- **Args**: `(NODE)`

  > The CRISP element type of the cooperative matrix a coop-op node operates on.  >   >    Sources, in order:  >      1. the node's own `(coop-matrix ELEM rows cols use)` type   — :fill / :load  >      2. its VALUE node's type                                    — :store, whose own type is 'void  >      3. its TENSOR node's element type                           — :prefetch, which has no matrix  >    Anything unrecognised yields FLOAT, the pre-155 behaviour.


---
### DEFUN `%SPV-INT-WIDTHS`
- **Args**: `(TXT)`

  > Alist of (type-id-string . width) for every OpTypeInt in TXT.  >    Endeavour 155: needed because a bf16 cooperative matrix's component type is an INTEGER.


---
### DEFUN `%SPV-COOP-MATRICES`
- **Args**: `(TXT)`

  > List of (RESULT-ID COMPONENT-WIDTH USE KIND) for every TypeCooperativeMatrixKHR in TXT.  >   >    KIND is :FLOAT or :INT — Endeavour 155, because Intel encodes a bf16 matrix as 16-bit INTEGER  >    components with the bfloat-ness carried by the MulAdd operands mask, so width alone no longer  >    identifies the element type.  Either field may be NIL when the operand is not a scalar type or  >    not a resolvable constant; callers must treat NIL as 'unknown', never as 'fine'.


---
### DEFUN `%VALIDATE-COOP-OPERAND-ELEM`
- **Args**: `(SPV-PATH WANT-WIDTH LABEL &KEY REQUIRE-EXT INT-COMPONENTS)`

  > Assert that EVERY A/B cooperative matrix in SPV-PATH has component width WANT-WIDTH — and, when  >    INT-COMPONENTS, that they are INTEGER components rather than float ones — and that every  >    Accumulator is 32-bit float.  LABEL names the element type for the failure text; REQUIRE-EXT,  >    when given, must appear in the module.  >   >    Endeavour 155: the INT-COMPONENTS distinction is the difference between fp16 and bf16 on Intel.  >    Both are 16 bits wide; only the KIND separates them, so checking width alone would let a bf16  >    kernel silently emit fp16 matrices and still pass.  >   >    DEGRADES TO PASS when llvm-spirv is unavailable (a CUDA-only box has no bundled bin/), matching  >    %spv-contains-opcode-p: returns NIL only when the module WAS disassembled and the property is  >    definitively absent.


---
### DEFUN `%COOP-OP-ELEM-LLVM`
- **Args**: `(NODE)`

  > The LLVM type for a coop-op node's component type (see %coop-node-elem).  >   >    Endeavour 155: BFLOAT16 lowers to a 16-BIT INTEGER, not to LLVM `bfloat`.  That is how Intel  >    encodes a bf16 cooperative matrix (see header) — the type carries no float-ness and the MulAdd  >    operands mask supplies it.  i16 is also the correct width for the tile ADDRESS arithmetic, so  >    one answer serves both uses.  >   >    Endeavour 204: CHAR / UCHAR are i8 and INT / UINT are i32; the sign is the operands mask's job.


---
### DEFUN `%COOP-COERCE-SCALAR`
- **Args**: `(BUILDER VAL WANT-TY NAME)`

  > Coerce scalar VAL to WANT-TY, if it is not already that type.  >   >    Float-to-float goes by fptrunc / fpext (Endeavour 155, fp16).  >   >    FLOAT TO i16 IS THE bf16 FILL.  A bf16 cooperative matrix has INTEGER components, so filling  >    one with a literal `0.0` means storing that float's BF16 BIT PATTERN as an i16.  bfloat16 is  >    the top half of an IEEE f32, so the encoding is a bitcast to i32, a 16-bit logical shift right,  >    and a truncate — no bfloat type is introduced anywhere, which is the entire point (see the bf16  >    header).  This truncates rather than round-to-nearest; for the 0.0 that fills every accumulator  >    and operand tile it is exact, and a rounding form would need a bfloat type or a carry chain to  >    express.  >   >    INTEGER TO INTEGER IS THE int8 FILL (Endeavour 207).  A `char` operand tile filled with the  >    literal `0` arrives as an i32 and must become an i8, or the CompositeConstruct call disagrees  >    with its own declaration and llvm-spirv refuses the module ('Can't translate function  >    pointer').  Narrowing truncates and widening sign-extends; the sign of a cooperative-matrix  >    element is the MulAdd operands mask's job, so sign-extension is only ever applied to a literal.  >   >    LLVM has no direct cast between two DIFFERENT 16-bit float types, so half<->bfloat16 would route  >    through f32; that path cannot arise from a literal today.


---
### DEFUN `%ELEM-LLVM-BYTES`
- **Args**: `(ELEM-LLVM)`

  > Bytes per element for an LLVM scalar type, defaulting to 4 — which is what every hardcoded  >    constant this replaces assumed.  >   >    Endeavour 155 (bf16): must handle INTEGER types, not just floats.  Once bf16 lowered to i16,  >    the float-only lookup returned NIL and fell back to 4, so %block-prefetch again described a  >    2-byte surface as 4-byte — twice as wide as the data, off the end of the allocation.  The  >    symptom was the one already seen for fp16: a constant ~500 ms at every problem size with wrong  >    results, i.e. a GPU fault and reset, in the kernel that prefetches and not in the one that  >    does not.


---
### DEFUN `%LLVM-CONST-INT-VALUE`
- **Args**: `(VAL)`

  > If VAL is an LLVM ConstantInt, its signed value; otherwise NIL.


---
### DEFUN `%LLVM-INSTR-OPCODE`
- **Args**: `(VAL)`

  > If VAL is an LLVM Instruction, its opcode as an LLVMOpcode integer; otherwise NIL.  >   >    Guarded by LLVMIsAInstruction because LLVMGetInstructionOpcode is an unchecked  >    unwrap<Instruction> -- handing it a constant or a function argument crashes the process.  That  >    exact trap is what BUG 033 turned out to be, in LLVMInstructionSetDebugLoc.


---
### DEFVAR `*173-SUBGROUP-PINNED*`

  > T when the kernel currently being generated had its SPIR-V subgroup size pinned by 156.  >    Set by %emit-spirv-subgroup-size-execution-mode at function setup, read by  >    %shuffle-check-pinned (endeavour 173, D7).


---
### DEFUN `%173-ENSURE-GRAD-DISPATCH-DECLS`
- **Args**: `(SEMANTIC-FUNCTION)`

  > BUG 066: a _GRAD kernel has no entry in *kernel-dispatch-declarations* under its OWN name, so  >    %emit-spirv-subgroup-size-execution-mode read a NIL local-size for it and declined to pin --  >    leaving every differentiated kernel on Intel running at a driver-chosen subgroup size while  >    its forward twin was pinned.  >   >    The gradient kernel is launched with the same GEOMETRY as its forward kernel, so it inherits  >    those keys and only those; see *GRAD-INHERITABLE-DISPATCH-KEYS* for why the rest stay behind.  >   >    If another generated-kernel suffix ever joins _GRAD, this needs widening.


---
### DEFUN `%EMIT-SPIRV-SUBGROUP-SIZE-EXECUTION-MODE`
- **Args**: `(FUNC MODULE SEMANTIC-FUNCTION)`

  > Endeavour 156 Phase 0: pin kernel FUNC's subgroup size to the active hardware profile's  >    :simd-width, so the width Crisp ASSUMES when computing warp counts and the width IGC COMPILES  >    are the same value by contract rather than by coincidence.  >   >    Attaches !intel_reqd_sub_group_size to the kernel.  The LLVM->SPIR-V translator turns that into  >    OpExecutionMode SubgroupSize together with the SubgroupDispatch capability it requires; writing  >    the execution mode directly does NOT work, because the capability would be missing and the  >    translator silently drops the mode (observed 2026-08-24).  >   >    Emits nothing -- preserving pre-156 behaviour exactly -- unless a profile names a :simd-width and  >    the kernel's compile-time local-size is a whole multiple of it that is at least as large.  See  >    the Phase 0 header for why that guard is deliberately narrow.  >   >    Endeavour 173 adds two things.  (a) A _GRAD kernel first inherits its forward kernel's dispatch  >    declarations, without which it could never be pinned at all -- see %173-ensure-grad-dispatch-decls  >    and BUG 066.  (b) Each branch records whether the size was pinned in *173-SUBGROUP-PINNED*, so a  >    shuffle generated later in this kernel can refuse a warp width nobody guaranteed (D7).  The flag  >    is set HERE, inside the decision, rather than re-derived by a second copy of these conditions.


---
### DEFUN `%SHUFFLE-INDEX-I32`
- **Args**: `(BUILDER IDX-VAL IDX-TYPE)`

  > Narrows a shuffle index/delta/mask to the i32 the hardware ops take.


---
### DEFUN `%SHUFFLE-PTX`
- **Args**: `(BUILDER MODULE OP VAL IDX WIDTH)`

  > One 32-bit shuffle via the NVVM intrinsics, which map 1:1 to shfl.sync.{idx,up,down,bfly}.  >   >    The `c` operand packs the segment mask with the clamp value exactly as CUDA does:  >    c = ((warpSize - width) << 8) | clamp, where clamp is 0 for .up and 0x1f otherwise.  >    Membermask is the full warp, which is legitimate because D6 rejects a shuffle reached  >    from divergent control flow -- every lane is here.


---
### DEFUN `%SHUFFLE-SPV-TARGET`
- **Args**: `(BUILDER LANE OP IDX WIDTH)`

  > The absolute target lane for a SPIR-V shuffle -- see the section header.  Clamps to LANE  >    itself when the source would leave the segment, which reproduces the CUDA own-value rule.


---
### DEFUN `%SHUFFLE-SPV`
- **Args**: `(BUILDER MODULE OP VAL IDX WIDTH)`

  > One 32-bit shuffle via the SPIR-V group-non-uniform ops.  Scope operand 3 = Subgroup.


---
### DEFUN `%SHUFFLE-EMIT-I32`
- **Args**: `(BUILDER MODULE OP VAL IDX WIDTH)`

  > One 32-bit shuffle on the active backend.


---
### DEFUN `%SHUFFLE-EMIT-I64`
- **Args**: `(BUILDER MODULE OP VAL64 IDX WIDTH)`

  > D9: the hardware moves 32 bits, so a 64-bit value is split into hi/lo halves, shuffled  >    SEPARATELY, and recombined.  Both halves take the same op, index and width, so the two  >    shuffles agree about which lane they are reading.


---
### DEFUN `%SHUFFLE-CHECK-PINNED`
- **Args**: `(LOCATION)`

  > NO LONGER CHECKS ANYTHING -- kept so the emit sites need no edit.  See  >    %175-CHECK-KERNEL-WARP-COLLECTIVE-PINNING, which asks the same question once per KERNEL over  >    the call graph instead of once per emitted shuffle inside whatever function happens to be  >    under construction.  The per-shuffle form could not see past its own function and therefore  >    refused every helper (BUG 076) while missing every kernel whose shuffle was in a helper.  >    On fold-back, delete this and its call in %shuffle-spv.


---
### DEFUN `%KERNEL-MMA-LOWERING`
- **Args**: `(SEMANTIC-FUNCTION)`

  > The lowering SEMANTIC-FUNCTION declared, or :coop-matrix when it declared none.  >   >    Reads the dispatch plist the analyzer populated, so the validation and the refusal have already  >    happened by the time codegen asks.


---
### DEFGENERIC `%COOP-TYPE-IMPL`
- **Args**: `(LOWERING ELEM-LLVM ROWS COLS USE)`

---
### DEFGENERIC `%COOP-FILL-IMPL`
- **Args**: `(LOWERING BUILDER MODULE INIT-VAL ELEM-LLVM ROWS COLS USE)`

---
### DEFGENERIC `%COOP-TENSOR-PTR+STRIDE-IMPL`
- **Args**: `(LOWERING BUILDER TENSOR-VAL OROW OCOL LAYOUT &OPTIONAL ELEM-LLVM)`

---
### DEFGENERIC `%COOP-MMA-IMPL`
- **Args**: `(LOWERING BUILDER MODULE A-VAL B-VAL C-VAL ELEM-LLVM M N K)`

---
### DEFVAR `*COOP-MMA-SIGNS*`

  > The signedness bits of the MulAdd operands mask for the multiply being emitted: A 1, B 2, C 4,  >    Result 8.  LLVM integer types carry no sign, so the Crisp types have to supply them.


---
### DEFUN `%COOP-SIGN-MASK`
- **Args**: `(A-NODE B-NODE C-NODE)`

  > The MatrixA/B/C/ResultSignedComponentsKHR bits for this multiply, from the operands' Crisp types.


---
### DEFGENERIC `%EMIT-PER-FRAG-BLOCK-LOAD-IMPL`
- **Args**: `(LOWERING SRC ENTRY COORDS)`

---
### DEFUN `%XE-NATIVE-SUBGROUP-WIDTH`

  > The subgroup width :xe-native fragments are laid out for.  Refuses anything but 16: the whole  >    per-lane shape below assumes it, and endeavour 156 Phase 0 pins the kernel's SubgroupSize to the  >    profile's :simd-width, so a mismatch here would be a real inconsistency rather than a preference.


---
### DEFGENERIC `%COOP-LOAD-IMPL`
- **Args**: `(LOWERING BUILDER MODULE TENSOR-VAL OROW OCOL ELEM-LLVM ROWS COLS
              USE LAYOUT)`

---
### DEFGENERIC `%COOP-STORE-IMPL`
- **Args**: `(LOWERING BUILDER MODULE TENSOR-VAL MATRIX-VAL OROW OCOL ELEM-LLVM
              ROWS COLS USE LAYOUT)`

---
### DEFUN `%CACHE-CONTROL-SPEC`

  > Parse CRISP_CACHE_CONTROL into a list of (CACHE-LEVEL . LOAD-CACHE-CONTROL) pairs for  >    CacheControlLoadINTEL, or NIL when unset/unrecognised (meaning: emit no decoration, which  >    is Crisp's historical behaviour of letting the driver choose).


---
### DEFUN `%ATTACH-CACHE-CONTROL-LOAD`
- **Args**: `(PTR MODULE)`

  > Decorate PTR with CacheControlLoadINTEL for each (level . control) in %CACHE-CONTROL-SPEC.  >   >    Emits, in LLVM IR terms, `!spirv.Decorations !{!{i32 6442, i32 LEVEL, i32 CONTROL}, ...}`  >    on the pointer-producing instruction; SPIRV-LLVM-Translator turns each inner node into an  >    OpDecorate CacheControlLoadINTEL.  6442 is the decoration's SPIR-V token.  >   >    GUARDED WITH LLVMIsAInstruction for the BUG 033 reason: LLVM's IRBuilder constant-folds, so  >    a `ptr` that came out of folding may be a Constant rather than an Instruction, and  >    LLVMSetMetadata is an unchecked unwrap<Instruction> that would corrupt or crash rather than  >    report.  A non-instruction pointer is simply left undecorated.  >   >    Returns PTR either way so it can be used inline.


---
### DEFUN `%XE-SURFACE`
- **Args**: `(BUILDER TENSOR-VAL ELEM-BYTES)`

  > The REAL surface of TENSOR-VAL, as the 2D block instructions want it:  >    (values base-ptr memory-width-bytes memory-height-rows memory-pitch-bytes).  >   >    Tensor layout: field 0 = parent storage {ptr,i64}, field 2 = strides, field 3 = extents.  >    Width and pitch are BYTES -- that is what carries the 64-byte hardware minimum, and it is why  >    the block cannot be passed off as its own surface the way %block-prefetch does.


---
### DEFUN `%XE-COORD`
- **Args**: `(BUILDER OROW OCOL)`

  > The <2 x i32> Coordinate for a 2D block access: x = column, y = row, both in ELEMENTS.


---
### DEFUN `%XE-NOTE-OPERAND-ELEM`
- **Args**: `(KIND)`

  > Record the operand element KIND for this kernel, refusing a disagreement.  >   >    The multiply's operand mask names A and B together, so two different 16-bit float encodings in  >    one kernel have no correct mask.  Refusing is the only honest answer.


---
### DEFUN `%XE-NATIVE-ELEM-KIND`
- **Args**: `(ELEM-LLVM)`

  > Classify a fragment element type as :bf16, :fp16, or refuse.  >   >    Both reach the instruction as raw 16-bit lanes, so the vector type cannot tell them apart -- only  >    the operand mask does (0x3000 vs 0xC00), and it must be right or the kernel runs and is wrong.  >   >    WHAT ARRIVES HERE, AND WHY IT IS NOT `bfloat`.  Endeavour 155 swapped llvm-bfloat-type's  >    symbol-function on the SPIR-V backend so that a bf16 element becomes **i16** before it reaches  >    any of this: Intel encodes a bf16 cooperative matrix as raw 16-bit integers, and emitting a real  >    `bfloat` needs SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement.  So by  >    the time a fragment type is built, bf16 already looks like i16 and only fp16 still says `half`.  >   >    `bfloat` is still accepted, because the rewrite is backend-conditional and a non-SPIR-V path  >    would deliver the real thing.  >   >    THE ONE AMBIGUITY, recorded so it is not discovered the hard way: a genuine 16-bit INTEGER matrix  >    would also arrive as i16 and be misread as bf16.  Crisp has no int16 MMA today -- the integer  >    shapes in the BMG profile are int8 (8 16 32) -- so nothing is currently misclassified.  When  >    int16 MMA arrives, this must be given the Crisp-level element type instead of the LLVM one.


---
### DEFUN `%BF16-DEST-AS-I16-P`
- **Args**: `(TO-TYPE-NAME TO-LLVM-TYPE)`

  > T when a cast's DESTINATION is a bfloat16 carried as i16 (the SPIR-V backend, endeavour 155) -- the  >    destination-side twin of %bf16-as-i16-p.  Checks both the Crisp type and the LLVM type, so a backend  >    that keeps a native bfloat is unaffected.


---
### DEFUN `%F32-TO-BF16-BITS-RNE`
- **Args**: `(BUILDER F32-VAL)`

  > Endeavour 186 (BUG 059 / 121): the bfloat16 bit pattern of F32-VAL as an i16, ROUNDED TO NEAREST  >    EVEN -- what `fptrunc float to bfloat` gives on a backend with a native bfloat type, so (to-bfloat16 x)  >    means the same thing on SPIR-V and PTX.  bfloat16 is the top half of an IEEE f32:  >      bits    = bitcast f32 -> i32  >      rounded = bits + 0x7FFF + ((bits >> 16) & 1)     ; ties go to the even upper half  >      result  = trunc (rounded >> 16) to i16  >    A NaN would round into an infinity's pattern, so NaN maps to the canonical quiet NaN 0x7FC0.  >    (%coop-coerce-scalar's fill TRUNCATES instead; it only ever encodes 0.0, where the two agree.)


---
### DEFUN `%BF16-AS-I16-P`
- **Args**: `(VAL FROM-TYPE)`

  > T when VAL is a bfloat16 that has already been rewritten to the i16 LLVM type.  >   >    Endeavour 155 swaps llvm-bfloat-type's symbol-function on the SPIR-V backend so bf16 becomes i16  >    before it reaches codegen -- Intel encodes bf16 matrices as raw 16-bit integers, and a real  >    `bfloat` needs SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement.  Any  >    code path that still assumes a float-typed value has to notice; this is how it notices.  >   >    Checks BOTH the Crisp type (it must really be bfloat16) and the LLVM type (it must really have  >    become i16), so a backend that keeps a native bfloat is unaffected.


---
### DEFUN `%GEN-SPIRV-SPLIT-BARRIER`
- **Args**: `(BUILDER MODULE PHASE)`

  > Emit one half of a split workgroup barrier.  >   >    PHASE is :arrive -> __spirv_ControlBarrierArriveINTEL, or :wait -> ...WaitINTEL.  Both take the  >    same three arguments as the fused __spirv_ControlBarrier and with the same values Crisp already  >    uses for (sync-workgroup): Scope=Workgroup(2), MemScope=Workgroup(2),  >    Semantics=AcquireRelease(8)|WorkgroupMemory(256) = 264.  >   >    Splitting changes WHEN the rendezvous blocks, not what it orders -- so the memory semantics are  >    deliberately identical to the fused form.  A reader comparing the two should see one difference,  >    the opcode.


---
### DEFPARAMETER `*GRAD-INHERITABLE-DISPATCH-KEYS*`

  > The dispatch-declaration keys a _GRAD kernel inherits from its forward twin: LAUNCH GEOMETRY  >    only.  Deliberately a whitelist rather than a blacklist -- a new scheduling key added to the  >    plist later must not start leaking into derivatives merely because nobody remembered to  >    exclude it.  See 152-DSMEM-Cluster/05.


---
### DEFPARAMETER `*WARP-COLLECTIVE-OPERATOR-NAMES*`

  > Operators whose correctness depends on the warp width the kernel actually runs at.  >    reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a  >    user writes, and listing them means the scan works whether or not they have been expanded.  >    Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.


---
### DEFUN `%175-USES-WARP-COLLECTIVE-P`
- **Args**: `(X)`

  > Syntactic: does X mention a warp collective anywhere?  Walks car and cdr separately so a  >    dotted form cannot trip it.


---
### DEFUN `%175-FN-USES-WARP-COLLECTIVE-P`
- **Args**: `(NAME)`

  > T if the function NAME's own body mentions a warp collective.


---
### DEFUN `%175-REACHES-WARP-COLLECTIVE-P`
- **Args**: `(KNAME)`

  > T if KNAME, or anything it transitively calls, mentions a warp collective.  >    Cycle-safe: a recursive call graph would otherwise not terminate.


---
### DEFUN `%175-CHECK-KERNEL-WARP-COLLECTIVE-PINNING`
- **Args**: `(SEMANTIC-FUNCTION PINNED-P)`

  > BUG 076 / 173 D7, at kernel scope.  Refuses a SPIR-V kernel that reaches a warp collective  >    without a pinned subgroup size.  >   >    Keeps the original wording ("cannot be pinned"), which 173-shuffles/errors/06 matches on.


---
### DEFUN `%PTX-MEMBAR-GL`
- **Args**: `(BUILDER MODULE)`

  > Emits @llvm.nvvm.membar.gl() -- PTX `membar.gl`, a DEVICE-scope memory fence.  >   >    membar.cta only orders memory as seen by other threads in the same CTA, which is precisely not  >    the reader in any cross-workgroup publication.  membar.gl orders it for the whole device.  >    (.sys, system scope, would also cover the host and peer devices and is more than any current  >    Crisp construct needs.)


---
### DEFUN `%GEN-SPIRV-MEMORY-BARRIER-WORKGROUP`
- **Args**: `(BUILDER MODULE)`

  > Emits @__spirv_MemoryBarrier(i32 2, i32 264) -- Scope=Workgroup(2),  >    Semantics=AcquireRelease(8) | WorkgroupMemory(256).  >   >    The device-scope twin passes (1, 520): Scope=Device(1) with CrossWorkgroupMemory(512).  Note  >    that %gen-spirv-memory-barrier's own docstring calls that scope "CrossWorkgroup(1)" -- a  >    misnomer, since 1 is Device in SPIR-V's Scope enum; CrossWorkgroup is a MEMORY SEMANTICS bit  >    (512), which is the other operand.  The behaviour was always right; only the name was confusing.


---
### DEFUN `%175-CAS-INT-WIDTH-FOR`
- **Args**: `(ELEM-TYPE)`

  > The integer width a CAS on ELEM-TYPE must use, or NIL when ELEM-TYPE is already an integer.  >    cmpxchg takes no float operands, so a float is reinterpreted at the same bit width.


---
### DEFUN `%208-ASM`
- **Args**: `(BUILDER ASM &OPTIONAL (CONSTRAINTS ~{memory}) RET-TYPE PTYPES
              ARGS)`

  > Endeavour 208.  One side-effecting inline-asm statement (void unless RET-TYPE).


---
### DEFUN `%208-IF`
- **Args**: `(BUILDER TEST THUNK &OPTIONAL (LABEL tc))`

  > Endeavour 208.  if (TEST) { THUNK } -- a then block and a merge block; the builder ends in the merge.


---
### DEFUN `%208-LINEAR-TID`
- **Args**: `(BUILDER MODULE)`

  > Endeavour 208.  The thread's linear index in the workgroup, i32.


---
### DEFUN `%208-SHARED-GLOBAL`
- **Args**: `(MODULE NAME LLVM-TYPE)`

  > Endeavour 208.  The addrspace(3) global NAME, created (undef, internal, 16-byte aligned) on first use.


---
### DEFUN `%208-TMEM-SLOT`
- **Args**: `(MODULE)`

  > Endeavour 208.  The shared word tcgen05.alloc writes the kernel's tensor-memory address into.


---
### DEFUN `%208-SYNC-MBAR-GLOBAL`
- **Args**: `(MODULE KERNEL N)`

  > Endeavour 208.  KERNEL's [N x i64] mbarriers, one per synchronous accumulate site.


---
### DEFUN `%208-POW2-COLUMNS`
- **Args**: `(COLUMNS)`

  > Endeavour 208.  The tcgen05.alloc column count for COLUMNS: a power of two, at least 32.


---
### DEFUN `%208-KERNEL-TC-INFO`
- **Args**: `(KERNEL-NAME)`

  > Endeavour 208.  KERNEL-NAME's *tcgen05-kernels* entry when it uses tensor memory on PTX, else NIL.


---
### DEFUN `%208-EMIT-TMEM-PROLOGUE`
- **Args**: `(BUILDER MODULE KERNEL-NAME)`

  > Endeavour 208 (D-208-4).  At kernel entry, for a kernel with tcgen05 accumulators:  >      warp 0:   tcgen05.alloc of the kernel's columns (a power of two >= 32) into __crisp_tmem_slot,  >                then relinquish_alloc_permit, so a second CTA on the SM is not kept waiting;  >      thread 0: mbarrier.init (count 1) of each synchronous site's mbarrier;  >      all:      fence::before_thread_sync, bar.sync, fence::after_thread_sync -- the alloc's store  >                to shared memory is weak, and this is the ordering the PTX ISA prescribes.


---
### DEFUN `%208-EMIT-TMEM-EPILOGUE`
- **Args**: `(BUILDER MODULE KERNEL-NAME)`

  > Endeavour 208 (D-208-4).  Before ret: every thread's tensor-memory work is ordered before a  >    bar.sync (fence::before_thread_sync / bar.sync / fence::after_thread_sync), then warp 0 frees the  >    allocation -- all of it must be freed before the kernel exits.


---
### DEFUN `%208-SMEM-DESC`
- **Args**: `(BUILDER BASE-PTR KSLICE-BYTE-OFF)`

  > Endeavour 208.  The 64-bit Blackwell shared-memory descriptor (CUTLASS UMMA::SmemDescriptor) of a  >    K-major operand under the 128-byte swizzle: start address >> 4 at [0,14), LBO 16 B (enc 1, unused  >    when swizzled), SBO 1024 B (enc 64: eight 128-byte rows per swizzle atom) at [32,46), VERSION 1 at  >    [46,48) -- the Blackwell marker -- base offset 0, layout SWIZZLE_128B = 2 at [61,64).  The K-slice  >    advances the start address by KSLICE-BYTE-OFF (32 bytes per K = 16 slice), as on wgmma.  >    NOTE that 2 at [61,64) is the same bit as wgmma's 1 at [62,64): only the version bit differs.


---
### DEFUN `%208-ENTRY-COUNTER`
- **Args**: `(BUILDER NAME)`

  > Endeavour 208.  An i32 counter alloca'd and zeroed in the entry block (it persists across loop  >    iterations).  Returns the alloca; the builder is left where it was.


---
### DEFUN `%208-COMMIT-ASM`
- **Args**: `(BUILDER MBAR-ADDR-I32)`

  > Endeavour 208.  tcgen05.commit: MBAR arrives (count 1) when every prior tcgen05 op of this thread  >    has completed.  Implies fence::before_thread_sync.


---
### DEFUN `%208-BARRIER-ADDR`
- **Args**: `(BUILDER BAR-VAL)`

  > Endeavour 208.  A barrier value (i64 of an addrspace(3) mbarrier) as the i32 shared address asm takes.


---
### DEFUN `%208-TMEM-LD32`
- **Args**: `(BUILDER MODULE TADDR)`

  > Endeavour 208.  tcgen05.ld.32x32b.x32 + wait::ld at TADDR: a list of 32 i32 values.


---
### DEFUN `%208-STAGE-BASE-I32`
- **Args**: `(BUILDER VAR-ENV STAGE SPEC)`

  > Endeavour 208.  The staging buffer's shared address (i32), as %199-stage-base-i32 finds it, from the  >    implicit scratch record named STAGE with canonical type SPEC.


---
### DEFUN `%208-GEN-TMA-STORE`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208.  (store-tile-at (to-bfloat16 D) C (ROW COL) :via :tma) from tensor memory.  Each warp  >    owns 32 accumulator rows (lane quarter warp mod 4), each thread one row.  Per 64-column chunk:  >      tcgen05.ld two x32 -> 64 f32 -> 32 packed 16-bit pairs;  >      the thread writes its 128-byte row into its warp's 4 KB staging slice -- two 16 x 64 boxes of  >        2 KB, SWIZZLE_128B: 16-byte chunk j of box row r lives at chunk j ^ (r mod 8) -- as 8 x st.shared.v4;  >      fence.proxy.async + bar.warp.sync; lane 0 issues the two box stores (rows +0 and +16), commit.  >    Before a slice is rewritten, lane 0 waits for its previous reads; once more at the end.  The slice is  >    warp mod (staging slices), so a warpgroup that is not at warp 0 still gets four distinct slices.


---
### DEFUN `%208-IDESC`
- **Args**: `(M N ELEM B-ELEM)`

  > Endeavour 208.  The 32-bit instruction descriptor (CUTLASS UMMA::InstrDescriptor):  >    c_format at [4,6) (F32 = 1, S32 = 2); a_format / b_format at [7,10) / [10,13) (F16 0, BF16 1,  >    TF32 2; UINT8 0, INT8 1); A and B K-major (bits 15, 16 = 0); N >> 3 at [17,23); M >> 4 at  >    [24,29).  Saturate (bit 3) stays 0: an s32 accumulator wraps, as mma.sync's does.


---
### DEFUN `%208-GEN-LD`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208.  tcgen05.ld.sync.aligned.32x32b.x32 + wait::ld: the thread's own lane (32(warp mod 4)  >    + lane) and the 32 columns of chunk C.  Phase 3: an s32 row (plist :int) keeps the cells as i32;  >    an f32 row bitcasts them.  Address = base + COLUMN + 32C + (lane << 16); the lane's  >    32(warp mod 4) part is (warp mod 4) << 21.  Returns the TCGEN05-ROW32-F32 record.


---
### DEFUN `%208-GEN-LOAD-SCALES`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208 phase 4.  One elected thread (lane 0 inside a warp-spec role, else thread 0 -- the  >    TMA load's own rule, so it is the same thread and in program order before the codes load's  >    arrive.expect_tx): mbarrier.expect_tx for every scale byte, then one cp.async.bulk per row block,  >    completing on the barrier.  No arrival: the barrier's count is the codes loads', as before.


---
### DEFUN `%208-CP-DESC`
- **Args**: `(BUILDER BASE-PTR BYTE-OFF)`

  > Endeavour 208 phase 4.  The tcgen05.cp source descriptor of one 512-byte scale atom: K-major,  >    no swizzle (layout 0), start >> 4 at [0,14), LBO 0 (one core matrix along K), SBO 128 B (enc 8:  >    8-row x 16-byte core matrices) at [32,46), version 1 at bit 46.  See isa-notes.md, Phase 4.


---
### DEFUN `%208-IDESC-BS`
- **Args**: `(M N INFO A-SF-ID B-SF-ID)`

  > Endeavour 208 phase 4.  The block-scaled instruction descriptor (CUTLASS InstrDescriptorBlockScaled):  >    b_sf_id [4,6), a_format [7,10), b_format [10,13), K-major (15, 16 = 0), N >> 3 [17,23),  >    scale_format bit 23 (UE4M3 0, UE8M0 1), M >> 4 [24,29), a_sf_id [29,31).  No c_format: D is f32.


---
### DEFUN `%208-EMIT-SYNC-WAIT`
- **Args**: `(BUILDER SITE MBAR-ADDR)`

  > Endeavour 208.  A synchronous site's wait: every executing thread waits for the site mbarrier's next  >    phase (parity from an entry-block visit counter), then fence::after_thread_sync.  Possible cleanup: %208-gen-mma  >    has the same code inline; it should call this.


---
### DEFUN `%208-GEN-MMA-BS`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208 phase 4.  The block-scaled D += (A*sA).(B*sB).  Lane 0 of the issuing warp:  >      1. tcgen05.cp.32x128b.warpx4 each scale atom into the site's scale columns -- A's atom a at  >         SF + 4a; B's row block j, atom a at SF + 4*aps + 4*(a*nb + j) (column n div 32 within a K atom);  >      2. four tcgen05.mma.kind::<block kind>, instruction kk reading scale atom (kk*spi) div 4 at  >         byte / half-word SF_ID (kk*spi) mod 4 -- a per-instruction instruction descriptor;  >      3. commit, to :on-complete's barrier or to the site's own mbarrier (then every thread waits).  >    The copies and MMAs come from one thread, so the tensor pipe keeps them in order (as CUTLASS).


---
### DEFUN `%213-SMEM-DESC-MN`
- **Args**: `(BUILDER BASE-PTR KSLICE-BYTE-OFF LBO-BYTES)`

  > Endeavour 213.  The Blackwell shared-memory descriptor of an MN-MAJOR 16-bit operand under the 128-byte  >    swizzle: 198's MN-major layout (CUTLASS Major::MN, B128 -- 64 MN elements per 128-byte row, 8 rows per  >    1024-byte atom; LBO = the stride between 64-wide MN atoms = one TMA box, LBO-BYTES; SBO = the stride  >    between 8-row K groups = 1024) with %208-smem-desc's Blackwell fields: VERSION 1 at [46,48) and  >    SWIZZLE_128B = 2 at [61,64).  The k16 slice advances KSLICE-BYTE-OFF = 16 rows x 128 B per slice.


---
### DEFUN `%208-GEN-MMA-PLAIN`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208.  The 16-bit / tf32 / int8 emitter (was %208-gen-mma).  D += A.B: lane 0 of the issuing warp builds the descriptors and issues K/16  >    tcgen05.mma.kind::f16 (the first with enable-input-d = !FRESH, the rest accumulating), then commits  >    -- to :on-complete's barrier, or to this site's own mbarrier, on which every executing thread then  >    waits (parity from an entry-block visit counter) before fence::after_thread_sync.  Returns D with  >    FRESH cleared.  >    Endeavour 213: a :b-mn node sets the instruction descriptor's transpose-B bit (16) and reads B through  >    %213-smem-desc-mn (LBO = one 64-wide TMA box of K rows, SBO 1024; the k16 slice advances 2048 bytes).


---
### DEFUN `%208-GEN-MMA`
- **Args**: `(NODE BUILDER MODULE VAR-ENV DI-BUILDER DI-SCOPE LOCATION-MAP)`

  > Endeavour 208.  Phase 4: a block-scaled MMA node (plist :block) goes to %208-gen-mma-bs; every other  >    one to %208-gen-mma-plain (by name).  Possible cleanup: one emitter with the two issue sequences.


---
### DEFUN `%224-CRISP-TYPE-BY-NAME`
- **Args**: `(NAME)`

  > Endeavour 224: the *crisp-types* entry of type NAME -- by symbol, else by name (package-blind),  >    else through its alias.  A one-element list, a call's return-type list such as (FLOAT) from an  >    accessor call, is its element.  NIL when there is none.


---
### DEFVAR `*225-CONST-TABLE-NAMES*`

  > Endeavour 225: (module-address . constant-addresses) -> the table's name, so a table's name is  >    computed once per module.  LLVM uniques constants within a context, so the addresses identify the  >    content inside one compile; the NAME comes from the printed values (%225-const-table-name).


---
### DEFUN `%MARK-FUNCTION-CONVERGENT`
- **Args**: `(FN MODULE)`

  > Adds the `convergent` function attribute to FN (a function of MODULE) and returns FN.  >    BUG 210: a call to a convergent function may not be made control-dependent on more values  >    by the optimizer, so a barrier or other collective can't be duplicated onto divergent  >    paths.  Adding it twice is harmless.


---
### DEFUN `%225-FNV1A-64`
- **Args**: `(STRING)`

  > Endeavour 225: the 64-bit FNV-1a hash of STRING's character codes -- deterministic across processes  >    and Lisp images, and over the WHOLE string (sxhash of a list only looks at a prefix).


---
### DEFUN `%225-CONST-TABLE-NAME`
- **Args**: `(CONSTS)`

  > Endeavour 225: the global name of the constant table holding the LLVM constants CONSTS:  >    __crisp_const_table_<n>_<FNV-1a of the printed constants>.  Was a hash of the constants' ADDRESSES  >    (different in every compile, and sxhash only saw a prefix of the list).  Cached per module.


---
### DEFPARAMETER `*226-SHARED-TENSOR-ALIGN*`

  > Endeavour 226 step 4b: the byte alignment every launcher gives a LOCAL scratch tensor's offset in the  >    dynamic shared window (hoist-cuda %cuda-shared-layout / %cuda-emit-local-scratch-tensor-arg, the C API's  >    crisp_launch shared offsets), and which the PTX kernel entry therefore ASSUMES (%226-assume-offset-aligned).  >    Known alignment lets LLVM merge a (complex float)'s two 32-bit halves into one 64-bit shared access:  >    fft! 56.6 -> 44.6 us at N = 1024 on the H100.  NIL: assume nothing (the pre-226 code).


---
### DEFUN `%226-ASSUME-OFFSET-ALIGNED`
- **Args**: `(BUILDER MODULE OFFSET ALIGN)`

  > Endeavour 226 step 4b: emit  llvm.assume((OFFSET & (ALIGN-1)) == 0)  for the i64 OFFSET.  The known low  >    bits flow through the window base (declared 128-aligned) into every address made from it, so LLVM's  >    alignment inference and load/store vectorizer can use them.  A launcher that broke the rule would get a  >    misaligned-address fault from the vector access, never a silent re-addressing.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\codegen\abi.lisp`

### DEFPARAMETER `*CACHED-INT32-TYPE*`

---
### DEFPARAMETER `*CACHED-INT64-TYPE*`

---
### DEFUN `GET-LLVM-RETURN-TYPE`
- **Args**: `(MODULE RETURN-TYPE-NAMES)`

  > Determines the LLVM return type from a list of Crisp type names.  >   Handles single values, void, and multiple values (by creating a struct).


---
### DEFUN `CRISP-TYPE-TO-LLVM-TYPE`
- **Args**: `(TYPE-SPEC MODULE)`

  > Resolves a Crisp type specifier (simple or parameterized) to an LLVM type.  >    Endeavor 122 Pass 4: (c-handle ...) -> addrspace-0 opaque pointer (the slot).


---
### DEFUN `IS-GLOBAL-STORAGE-HANDLE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns true if the type-spec represents a handle to global memory.


---
### DEFUN `%RECORD-BASE-FROM-LIST-FORM`
- **Args**: `(TYPE-SPEC)`

  > If TYPE-SPEC is a non-storage list form like (V-POINT :EARNESTNESS 3.0),  >    returns the base symbol V-POINT if it resolves to a user record type.  >    Otherwise returns NIL.  Plain symbols and storage list forms return NIL.


---
### DEFUN `GET-EXPANDED-TYPES`
- **Args**: `(TYPE-SPEC MODULE)`

  > Returns a list of LLVM types for a given Crisp type spec.  >    For cell/storage, returns exploded ptr+i64 types. For records, explodes recursively.  >    For (array T N), explodes to N copies of T's expanded types (SROA for record fields).  >    For others, returns (type).  >    If *target-backend* is :spirv or :ptx, upgrades pointers to Global Address Space (1).


---
### DEFUN `EXPLODE-VALUE`
- **Args**: `(BUILDER AGG-VAL TYPE-SPEC)`

  > Extracts components from an aggregate value if necessary. Returns a list of LLVM values.  >    Handles list-form parameterised record types like (V-POINT :EARNESTNESS 3.0).  >    For (array T N) fields: extracts N individual element values (SROA).


---
### DEFUN `IMPLODE-VALUE`
- **Args**: `(BUILDER COMPONENTS TYPE-SPEC MODULE)`

  > Combines components into an aggregate value if necessary. Returns a single LLVM value.  >    Handles list-form parameterised record types like (V-POINT :EARNESTNESS 3.0).  >    For (array T N) fields: assembles N scalar components into an array value (SROA).


---
### DEFUN `EXTRACT-PRIMARY-VALUE`
- **Args**: `(BUILDER VALUE TYPE-SPEC)`

  > If the type indicates an MVR (multiple return value) struct, extract the first element.  >    Otherwise return the value as is.  >    Used when a single-value context receives an MVR result.


---
### DEFUN `CREATE-LLVM-FUNCTION-TYPE`
- **Args**: `(MODULE RETURN-TYPES PARAM-NODES &OPTIONAL IS-ENTRY-POINT FN-NAME)`

  > Calculates the LLVM function type, handling parameter explosion.  >    When IS-ENTRY-POINT is non-NIL and *TARGET-BACKEND* is :PTX, demotes  >    shared (addrspace 3) and local (addrspace 5) pointer params to i64  >    so the resulting kernel image will be accepted by the CUDA driver  >    (see header comment in this overlay).  After demotion, runs the  >    PTX-entry verifier as a belt-and-suspenders check.  FN-NAME is used  >    only in the verifier's error message.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\compiler.lisp`

### DEFVAR `*GRID-FUNCTIONS*`

  > Maps grid function name → T.  >    Used to enforce that grid functions can only be called from  >    dispatch contexts (def-kernel or def-grid-function bodies).


---
### DEFUN `RUN-TOOL-COMMAND`
- **Args**: `(ARGS &KEY (LOG-PREFIX ))`

  > Runs a command using uiop:run-program.


---
### DEFUN `CRISP-INSTALL-ROOT`

  > The directory that holds Crisp's bin/ (libLLVM, llc, llvm-as, llvm-spirv, crisp-hoist-*).  >    When this process is a saved crisp-* executable living in a directory named bin -- the release  >    zip, the wheel, or this repo's own bin/ -- that is the parent of the executable's directory, so  >    crisp-compile works from any current directory.  Otherwise (an interactive SBCL, the test  >    runners, scripts) it is *default-pathname-defaults*, the current directory, as before.  >    Computed on every call: a value cached at build time would bake in the build machine's path.


---
### DEFUN `RESOLVE-TOOL-EXECUTABLE`
- **Args**: `(TOOL-BASE)`

  > Resolves the path to a tool executable.  >    Prefers bundled version in bin/ (under crisp-install-root), falls back to system PATH.  >    Robustness:  >    - Checks versioned suffixes (e.g. llc-21) if base name not in path.  >    - Falls back to bundled tool if system tool is missing even if CRISP_USE_SYSTEM_TOOLS is set.


---
### DEFUN `%EXTRACT-SPIR-KERNEL-INFO`
- **Args**: `(IR-TEXT KERNEL-POS)`

  > Extracts (values func-name define-pos brace-pos) for a kernel-pos in LLVM IR text.


---
### DEFUN `FIND-SPIR-KERNELS`
- **Args**: `(IR-TEXT)`

  > Find all SPIR kernel functions in LLVM IR text.  >    Returns list of (function-name start-pos end-pos-of-signature).


---
### DEFUN `EXTRACT-KERNEL-PARAMS`
- **Args**: `(IR-TEXT FUNC-START FUNC-END)`

  > Extract parameter types from a kernel function signature.  > Returns list of type strings (e.g., 'ptr addrspace(1)', 'i64', '%POINT').


---
### DEFUN `IR-TYPE-TO-OPENCL-METADATA`
- **Args**: `(IR-TYPE)`

  > Convert LLVM IR type to OpenCL metadata (addr-space, access-qual, type-name).  > Returns (values addr-space-int access-qual-string type-name-string).


---
### DEFUN `GENERATE-KERNEL-METADATA`
- **Args**: `(PARAMS METADATA-ID-BASE)`

  > Generate LLVM metadata definitions for kernel parameters.  >  Returns (values metadata-refs-string metadata-defs-string next-id).


---
### DEFUN `%MAX-METADATA-ID`
- **Args**: `(IR-TEXT)`

  > BUG 107.  The highest numbered metadata id defined in IR-TEXT (a line starting `!N = `), or -1  >    when there is none.


---
### DEFUN `INJECT-SPIR-KERNEL-METADATA`
- **Args**: `(IR-TEXT)`

  > Inject OpenCL kernel metadata for all SPIR kernels found in IR text.  > Returns modified IR text with metadata.  >   > Endeavour 156: PRESERVES any metadata LLVM already attached to the kernel (attribute-group refs,  > !dbg, !intel_reqd_sub_group_size) instead of overwriting it -- see the comment above.  >   > BUG 107: the kernel-arg metadata is numbered from above the highest id already in IR-TEXT, not  > from a fixed !100.


---
### DEFPARAMETER `*TILE-VISIT-MAX-STRIP-WIDTH*`

  > Endeavor 144 Phase 1: ceiling on the derived strip width.  >   >    MEASUREMENT-FITTED, not derived.  Swept on a B580 at 2048 (working set 50 MB vs 18 MB L2),  >    TFLOPS: linear 17.1, W=2 27.6, W=4 27.9, W=8 26.9, W=16 28.0.  So (a) essentially the WHOLE  >    win is captured by any W >= 2 — the grouped/linear distinction is worth ~60%, the width  >    within 2..16 only ~4% — and (b) W=8 sits in a reproducible local dip, confirmed at 1024 too  >    (W=4 23.2 vs W=8 22.4).  Hence 4 rather than the 8 this started at.  >   >    Because the win is essentially BINARY (grouped at all vs not), Phase 3's occupancy-derived  >    width would be a refinement, NOT a prerequisite — which is the opposite of what the  >    theory-first analysis suggested.  Re-check the clamp on H100: more SMs means a larger  >    resident set, which may prefer a wider strip.


---
### DEFUN `%TILE-VISIT-OVERRIDE`

  > Endeavor 144 Phase 1: read the CRISP_TILE_VISIT escape hatch.  Returns :linear (force the  >    old order), an INTEGER (force that strip width), or NIL (derive it).  >   >    Per decision D1 the escape hatch is a compiler-level knob, never kernel syntax — a kernel  >    must not encode a machine-tuning constant.  It is an env var rather than a CLI flag only  >    because that needs no main.lisp surgery; it should GRADUATE to `--tile-visit=linear|grouped|grouped:N`  >    once the width formula settles.  Its real job right now is sweeping W empirically so the  >    formula can be fitted to measurements instead of guessed.


---
### DEFUN `%TILE-VISIT-STRIP-WIDTH`
- **Args**: `(N TILE-SIZES)`

  > Endeavor 144 Phase 1: the column-strip width for a rank-N tile-stride whose tile is  >    TILE-SIZES.  1 means 'walk linearly' (the caller then emits the untouched expansion).  >   >    Reads the ACTIVE PROFILE's measured :tile-visit-strip-width.  Absent => 1 => linear, so any  >    profile that does not explicitly opt in keeps the original behaviour.  This replaced a  >    derivation from :l2-cache-size, which was refuted by measurement on two devices (+63% on one,  >    -14% on the other, both supplying that key) — see the block comment above.  >   >    Still gated to rank 2 with a compile-time (M N) size-list: the swizzled expansion is written  >    for a 2-D tile grid, and the width is meaningless without knowing the tile shape.  >    CRISP_TILE_VISIT overrides everything, for bisecting and for sweeping the width empirically.


---
### DEFUN `%ENSURE-NVPTX-TARGET-INITIALIZED`

  > Register the NVPTX target/MC so LLVMGetTargetFromTriple can resolve  >    nvptx64-nvidia-cuda.  Called before every target machine is made.  >   >    BUG 211: there is NO Lisp-side 'already done' flag.  initialize-compiler's  >    use-foreign-library makes SBCL close and reopen LLVM-C.dll, which empties  >    LLVM's target registry; a flag that survived the reload stopped NVPTX from  >    being registered again, so every compile after the first in a process ran  >    O3 with a NULL target machine (no NVPTX TTI: no partial / runtime unroll).  >    LLVM's own registration is idempotent (RegisterTarget returns early for a  >    registered target; pass initializers run once), so calling it every time is  >    cheap and cannot go stale.


---
### DEFUN `%MAKE-TARGET-MACHINE-FOR-MODULE`
- **Args**: `(MODULE)`

  > Best-effort TargetMachine from MODULE's triple: NVPTX -> a real TM (target-  >    aware opt/TTI); an unregistered target (e.g. spir64) -> NULL, which is the  >    target-independent behavior opt fell back to on the SPV path anyway.  >   >    BUG 211: an nvptx triple that yields NO target machine is logged as a  >    warning -- O3 then silently loses NVPTX's tuning (it did, for every compile  >    after the first in a process, until BUG 211 was fixed).


---
### DEFUN `%RUN-PASSES-IN-PROCESS`
- **Args**: `(INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)`

  > Parse INPUT-LL-FILE into a fresh context, run PASSES-STRING (new pass manager)  >    in-process via the loaded libLLVM, and write the optimized IR to  >    OUTPUT-LL-FILE.  Returns T on success, NIL on any failure (caller falls back  >    to the unoptimized IR).


---
### DEFUN `%RUN-OPT-O3`
- **Args**: `(INPUT-LL-FILE OUTPUT-LL-FILE)`

  > Run default<O3> on INPUT-LL-FILE in-process (libLLVM), writing OUTPUT-LL-FILE.  >    Returns T on success, NIL on failure (caller falls back to unoptimized IR).


---
### DEFPARAMETER `+SPV-OPT-PIPELINE+`

  > Full -O3 pipeline for SPV builds.  Safe now that the call-site CC  >    mismatch (see overlay header) is fixed in `%build-function-call` and  >    `generate-node-ir semantic-funcall` below.


---
### DEFUN `%LL-HAS-SPIRV-ILLEGAL-INT-P`
- **Args**: `(LL-FILE)`

  > T if LL-FILE mentions an integer type iN with N NOT in SPIR-V's legal set  >    {1,8,16,32,64}.  opt's default<O3> can synthesize odd widths (e.g. i33 from the  >    umul-high / (a*b)>>1 idiom) that llvm-spirv rejects with `InvalidBitWidth`.


---
### DEFUN `%RUN-OPT-PIPELINE`
- **Args**: `(INPUT-LL-FILE OUTPUT-LL-FILE PASSES-STRING)`

  > SPV opt (in-process).  Run PASSES-STRING, but if the optimized IR contains a  >    SPIR-V-illegal integer width, discard it and return NIL so the caller falls  >    back to the unoptimized IR — llvm-spirv can't translate e.g. i33, whereas the  >    PTX path (llc/NVPTX) legalizes it fine, so this guard is SPV-only.


---
### DEFUN `%MODULE-USES-COOP-MATRIX-P`
- **Args**: `(MODULE)`

  > T if MODULE declares/calls any __spirv_CooperativeMatrix* builtin (Endeavor 133) — used  >    to add --spirv-ext=+SPV_KHR_cooperative_matrix only when needed.


---
### DEFUN `%MODULE-USES-2D-BLOCK-IO-P`
- **Args**: `(MODULE)`

  > T if MODULE declares/calls any __spirv_Subgroup2DBlock* builtin (Endeavor 142 — prefetch / block  >    load / block store) — used to add --spirv-ext=+SPV_INTEL_2d_block_io only when needed.


---
### DEFUN `%INJECT-CACHE-CONTROL-DECORATIONS`
- **Args**: `(LL-PATH)`

  > Re-attach CacheControlLoadINTEL !spirv.Decorations to the pointer operands of every  >    __spirv_CooperativeMatrixLoadKHR call in the post-opt LLVM IR at LL-PATH, in place.  >   >    No-op when CRISP_CACHE_CONTROL is unset.  Returns the number of pointer definitions  >    decorated, so the caller can log it and a zero can be NOTICED rather than assumed away.


---
### DEFUN `%175-LL-USES-FLOAT-ATOMIC-MINMAX-P`
- **Args**: `(LL-PATH)`

  > T when the emitted .ll text at LL-PATH contains a floating-point `atomicrmw fmin`/`fmax`,  >    which is what requires SPV_EXT_shader_atomic_float_min_max.  >   >    Deliberately narrow, in the same shape as %ll-uses-fp16-atomic-fadd-p: both `atomicrmw` and  >    the fp opcode must appear on the SAME line, which is how LLVM prints the instruction.  An  >    INTEGER atomic min/max (atomicrmw min / umax / ...) needs no extension and must not raise the  >    flag, which is why only the f-prefixed opcodes are tested.


---
### DEFPARAMETER `+LL-SSA-NAME-RE+`

  > Endeavour 192.  An unquoted LLVM SSA name (named or numbered).


---
### DEFUN `%LL-SPLIT-TOP-LEVEL-COMMAS`
- **Args**: `(S)`

  > Endeavour 192.  Split S on commas outside () [] {} <> -- LLVM 21 parameter attributes such as  >    captures(ret: address, provenance) contain commas.


---
### DEFUN `%LL-DEFINE-INFO`
- **Args**: `(LINE)`

  > Endeavour 192.  For a `define ... @NAME(PARAMS) ...` line return (values NAME PARAMS), PARAMS a  >    list of (SSA-NAME . POINTER-ADDRSPACE1-P) in order; NIL for any other line.


---
### DEFUN `%LL-POINTER-ROOTS`
- **Args**: `(NAME DEFS PARAMS MEMO)`

  > Endeavour 192.  The set (list) of addrspace(1) POINTER-parameter indices that the SSA value NAME  >    is derived from, walking getelementptr / bitcast / addrspacecast / inttoptr / phi / select.  DEFS: SSA name  >    -> right-hand side text.  PARAMS: SSA name -> (index . pointer-p).  MEMO guards cycles (a phi  >    reached again contributes nothing).


---
### DEFUN `%PTX-ELEM-ASM`
- **Args**: `(ELEM)`

  > Endeavour 192.  (values PTX-SUFFIX ASM-CONSTRAINT) for an LLVM scalar type the hinted ld/st  >    handles, or NIL (that access is left unhinted).


---
### DEFUN `%LL-TYPE-SHAPE`
- **Args**: `(TYPE)`

  > Endeavour 192.  For an LLVM type string return (values LANES ELEM): LANES 1 for a scalar,  >    2 or 4 for <N x ELEM>; NIL for anything else.


---
### DEFUN `%PTX-TARGET-SM`

  > Endeavour 192.  The PTX target's SM number (sm_90a -> 90), defaulting to 80.


---
### DEFUN `%PTX-CACHE-OP`
- **Args**: `(KIND INTENT PREFETCH READONLY LANES SUFFIX)`

  > Endeavour 192.  (values OPCODE POLICY-P) for a hinted PTX access.  KIND :load / :store.  >    Qualifier order follows the PTX grammar ld.global{.cop}{.nc}{.L1::evict_last}{.L2::cache_hint}  >    {.L2::NB}{.vN}.type: :streaming -> .cs; :no-l1 -> .cg; :reused -> .L2::cache_hint with an  >    evict_last policy register (POLICY-P true: the caller emits the createpolicy and passes %crp) on  >    sm_80+, else L1::evict_last (loads only); PREFETCH (loads) -> .L2::NB; READONLY (loads) -> .nc.  >    Every combination this produces was assembled by CUDA 12.4 ptxas for sm_80 and sm_90.


---
### DEFUN `%LL-ALIGN-OF`
- **Args**: `(TAIL)`

  > Endeavour 192.  The `align N` value in an instruction TAIL, or NIL.


---
### DEFUN `%PTX-POLICY-WRAP`
- **Args**: `(POLICY-P BODY)`

  > Endeavour 192.  BODY (one PTX instruction, ending in ;) wrapped in its own scope with an  >    L2 evict_last access policy in %crp when POLICY-P; BODY unchanged otherwise.  Lines are  >    separated with the LLVM string escapes \0A\09 (newline, tab).


---
### DEFUN `%PTX-HINTED-LOAD-LINES`
- **Args**: `(RESULT TYPE PTR INTENT PREFETCH READONLY TAIL COUNTER)`

  > Endeavour 192.  Replacement lines for `RESULT = load TYPE, ptr addrspace(1) PTR TAIL`, or NIL  >    when the access cannot be hinted (unsupported type, or a vector load not naturally aligned --  >    a .v4 ld needs 16-byte alignment, and LLVM marks a weaker one by splitting it).  COUNTER makes  >    the helper names unique within the file.


---
### DEFUN `%PTX-HINTED-STORE-LINES`
- **Args**: `(TYPE VALUE PTR INTENT TAIL COUNTER)`

  > Endeavour 192.  Replacement lines for `store TYPE VALUE, ptr addrspace(1) PTR TAIL`, or NIL when  >    the access cannot be hinted (see %ptx-hinted-load-lines; :reused below sm_80 has no store form).


---
### DEFUN `%SPV-CACHE-CONTROLS`
- **Args**: `(KIND INTENT)`

  > Endeavour 192.  ((LEVEL . CONTROL) ...) for a SPIR-V CacheControl{Load,Store}INTEL decoration,  >    level 0 = L1, 1 = L3.  Load controls: Uncached 0, Cached 1, Streaming 2.  Store controls:  >    Uncached 0, WriteThrough 1, WriteBack 2, Streaming 3.  NIL for :default (no decoration).


---
### DEFUN `%LL-MAX-METADATA-ID`
- **Args**: `(LINES)`

  > Endeavour 192.  The largest N of a `!N = ` definition in LINES (0 when none).


---
### DEFUN `%LL-KERNELS-WITH-CACHE-ENTRIES`
- **Args**: `(LINES)`

  > Endeavour 192.  T when some `define` in LINES names an entry point with a non-empty  >    *KERNEL-CACHE-HINT-TABLE* entry -- so the pass (and the extra vectorizer run) costs nothing for  >    kernels that carry no hint and no read-only argument.


---
### DEFUN `%LL-READ-LINES`
- **Args**: `(PATH)`

  > Endeavour 192.  The lines of the text file PATH, as a vector.


---
### DEFUN `%APPLY-CACHE-HINTS-TO-LL`
- **Args**: `(LL-PATH BACKEND)`

  > Endeavour 192.  Lower :cache hints in the POST-OPT LLVM IR at LL-PATH, in place, for BACKEND  >    (:ptx or :spirv).  Returns the number of accesses rewritten.  >   >    Every addrspace(1) load / store inside an entry point listed in *KERNEL-CACHE-HINT-TABLE* has its  >    pointer walked back to a kernel argument (%ll-pointer-roots); the argument's entry decides:  >      PTX   -- a :cache hint (intent or prefetch) replaces the access with an `asm sideeffect` ld/st  >               carrying the qualifiers (memory-clobbered for ordering; ptxas still schedules it as  >               an ordinary load).  A read-only argument without a hint gets !invariant.load back,  >               which -O3 drops when it narrows a lane-accessed vector load (BUG 134).  The  >               load/store vectorizer is run FIRST, so hinted accesses are already vector-width.  >      SPIRV -- a :cache intent decorates a fresh zero-offset GEP of the pointer with  >               CacheControl{Load,Store}INTEL !spirv.Decorations (llvm-spirv keeps them; -O3 would not  >               have).  The GEP is typed with the ACCESSED type: an i8 GEP makes llvm-spirv insert a  >               pointer bitcast, and the access then goes through the undecorated bitcast.  Prefetch size and read-only-ness have no SPIR-V mapping here.  >    Accesses whose pointer has no single root, and types the asm path does not handle, are left as  >    they are (a hint is never required for correctness).  An argument the function stores to,  >    updates atomically, or passes to a call is never (re-)marked read-only, whatever its position.


---
### DEFUN `%LL-USES-CACHE-CONTROL-DECORATIONS-P`
- **Args**: `(LL-PATH)`

  > Endeavour 192.  T when the .ll text at LL-PATH carries a CacheControl{Load,Store}INTEL  >    !spirv.Decorations node (6442 / 6443), so llvm-spirv must be given SPV_INTEL_cache_controls.


---
### DEFUN `COMPILE-TO-SPIRV`
- **Args**: `(MODULE OUTPUT-PATH &KEY DEBUG-P)`

  > Compiles an LLVM Module to SPIR-V via opt (full -O3) -> llvm-as -> llvm-spirv.


---
### DEFUN `%REMOVE-DEAD-ARRAY-RETURNING-FUNCTIONS`
- **Args**: `(MODULE)`

  > Scans MODULE for functions whose return type is an LLVM array type  >    ([N x T]) and that have no uses (no callers in this module).  >    Deletes each such function.  >   >    This is Part 2 of the IGC bug 028 workaround.  >    Returns the number of functions deleted.


---
### DEFUN `%LL-NEEDS-PTX84-P`
- **Args**: `(LL-FILE)`

  > T when LL-FILE holds a mixed-sign wgmma, which ptxas accepts only at PTX ISA 8.4.  Read from the  >    emitted IR so that every other module keeps llc's default version.


---
### DEFUN `%LL-NEEDS-PTX87-P`
- **Args**: `(LL-FILE)`

  > Endeavour 208 phase 4.  T when LL-FILE holds a block-scaled tcgen05.mma (kind::mxf8f6f4 / mxf4 /  >    mxf4nvf4 .block_scale), which ptxas accepts only at PTX ISA 8.7.  Read from the emitted IR, as  >    %ll-needs-ptx84-p, so every other module keeps llc's default version.


---
### DEFUN `COMPILE-TO-PTX`
- **Args**: `(MODULE OUTPUT-PATH &KEY (COMPUTE-CAPABILITY sm_80) DEBUG-P)`

  > Compiles an LLVM Module to PTX using llc.  >    Pipeline: IR -> opt -O3 (if available) -> llc -> PTX.  >    COMPUTE-CAPABILITY: Target GPU architecture (sm_50, sm_75, sm_86, etc.)  >                        sm_80 = Ampere (required for endeavor 114's cp.async path).  >                        Pre-Ampere targets can pass an explicit value if needed,  >                        but kernels using request-load-tile / await-request will  >                        fail to compile on anything earlier.


---
### DEFUN `REGISTER-BUILTINS`

  > Registers built-in storage handle templates (storage, cell, tensor) and  >    their system-generated accessor functions.  Called by initialize-compiler.


---
### DEFVAR `*DIFFERENTIABLE-HOF-STORE*`

  > Maps HOF function name to info plist for inline backward differentiation.


---
### DEFVAR `*IMPLICIT-SCRATCH-SIZE-EXPR-MAP*`

  > Maps implicit scratch tensor param-name → size-expr form as written by the user  >    (e.g. :match-warp-tile, 1, 4).  Used by generate-implicit-signature for metadata.


---
### DEFVAR `*REDUCTION-LAUNCH-INIT*`

  > Endeavour 179.  (KERNEL-NAME . PARAM-NAME) -> the :launch-init plist for that kernel parameter,  >    e.g. (:identity 0.0).  Filled during analysis by the :atomic / :cas reduction lowerings, which  >    combine INTO their return cell, so the host must put the identity there before every launch.  >    Read by generate-declared-signature.  A PERSISTENT global cleared by initialize-compiler, like  >    *implicit-scratch-size-expr-map*: metadata emission runs after compile-module returns.


---
### DEFVAR `*KERNEL-DISPATCH-DECLARATIONS*`

  > Maps kernel name symbol → plist of dispatch declarations extracted from def-kernel.  >    Keys: :global-size, :local-size, :num-groups. Values: the raw s-expression forms  >    e.g. :global-size = (global-size :derive-from (width height) :strategy :one-thread-per).


---
### DEFVAR `*KERNEL-OCCUPANCY-TARGETS*`

  > Endeavour 182.  Kernel name -> its DECLARED (occupancy-target N) value: a positive integer, or NIL  >    for an explicit opt-out.  A kernel ABSENT from the table declared nothing, so the hardware profile's  >    :stream-occupancy-target applies if the kernel streams.  Written by internal-def-function for every  >    entry point it analyzes (and removed when the declaration is gone), so a recompile cannot see a stale  >    entry.


---
### DEFVAR `*STREAM-FUNCTIONS*`

  > Endeavour 182.  Function name -> T when its own body contains a stream loop (a loop-vector-stride,  >    which reduce-vec expands to).  Recorded by %expand-loop-vector-stride-form against  >    *analyzing-function*.  A stream loop in a separately defined grid function marks THAT function, not  >    the kernel calling it -- such a kernel gets no automatic bound (declare one).


---
### DEFVAR `*ANALYZING-FUNCTION*`

  > Endeavour 182.  The name of the function internal-def-function is analyzing, or NIL.


---
### DEFUN `REGISTER-FOREIGN-FUNCTION`
- **Args**: `(C-NAME SIGNATURE &OPTIONAL BACKWARD-NAME)`

  > Registers a (def-foreign-function C-NAME SIGNATURE [BACKWARD-NAME]). SIGNATURE  >    is a Crisp arrow spec, possibly wrapped as (function (...)) from #'(...).  >    Builds a single function-signature in *function-table* (synthetic param names;  >    only the types matter for resolution) and records the verbatim C name in  >    *foreign-functions*.  >   >    Endeavor 123 (FFI-AD): when BACKWARD-NAME is supplied, also wires the foreign  >    function into *differentiable-functions* (via %register-foreign-backward) so a  >    call to it inside a --differentiate kernel routes its backward pass through  >    BACKWARD-NAME (the user-supplied VJP).


---
### DEFUN `%REGISTER-FOREIGN-BACKWARD`
- **Args**: `(C-NAME PARAMS RETURN-TYPES BACKWARD-NAME)`

  > Endeavor 123 (FFI-AD): registers C-NAME in *differentiable-functions* so the  >    backward walk (%handle-sub-fn-call-backward / the void-statement branch ->  >    %emit-foreign-backward) drives the user-supplied VJP BACKWARD-NAME.  >   >    Unlike the sub-function convention (%count-differentiable-contributions, which  >    treats integer scalars as gradient-inert), FFI treats every active scalar  >    input — float AND integer — as differentiable, matching Crisp's kernel-level  >    integer differentiation.  >   >    Stored slots:  >    - :ACTIVE-SCALAR-INDICES — param positions of float/int scalars, in forward  >      order. The VJP returns one gradient per such input (accumulated into that  >      input's adjoint). :N-FLOAT-PARAMS mirrors the count for legacy callers.  >    - :POINTER-PARAM-INDICES — param positions of c-pointer / voidp (active  >      memory) inputs. Each gets a shadow pointer appended to the VJP call,  >      sourced from <storage>_GRAD (Pass 2 shadow routing).  >    - Handles (c-handle) and other types are passive: in neither list, so they  >      contribute no seed, no shadow, and no returned gradient.


---
### DEFUN `%FFI-ACTIVE-SCALAR-PARAM-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC is an active (differentiable) scalar for FFI VJP purposes:  >    a float-category OR integer-category scalar. Integers are active here (Crisp  >    differentiates them, promoting gradients to float/double), in contrast to the  >    sub-function delta convention which treats integer scalars as inert.


---
### DEFUN `%FFI-POINTER-PARAM-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC is a c-pointer / voidp (active memory) for FFI shadow routing.  >    voidp is matched by name (it is a convenience alias for a generic c-pointer  >    and may not canonicalize to a (c-pointer ...) head).


---
### DEFVAR `*MATH-PRECISION*`

  > Endeavor 126: active math-precision mode for FP codegen — :ieee (plain, strict FP)  >    or :fast (per-instruction fast-math flags stamped on FP ops). Set by  >    initialize-compiler from --math-precision / --force-math-precision. Default :ieee  >    (PENDING DECISION 2026-07-02): the language's stated default is `fast`, but  >    flipping it globally breaks every numerical-correctness check (HOIST-EXPECT exact  >    output, VERIFY-AUTODIFF finite-difference) — those must run under :ieee. Kept :ieee  >    until we decide precise-default (nvcc/clang style, fast opt-in) vs. fast-default +  >    forcing :ieee for all correctness runs.


---
### DEFVAR `*FORCE-MATH-PRECISION*`

  > Endeavor 126: when non-NIL (:fast/:ieee), the --force-math-precision hard override  >    is active — it LOCKS the precision, so in-source `(declaim (precision …))` and  >    `with-precision` choices are ignored. NIL means no force: declaim (pass 4) /  >    with-precision (pass 5) may set *math-precision*. Precedence:  >    --force > with-precision > declaim > --math-precision > default(:ieee).


---
### DEFVAR `*DENORMAL-HANDLING*`

  > Endeavor 126: subnormal handling for FP codegen — :preserve (strict IEEE gradual  >    underflow) or :ftz (flush subnormals to sign-preserved zero). Orthogonal to  >    *math-precision*. Set by initialize-compiler from --denormal-handling. Stamped as  >    the `denormal-fp-math` function attribute (PTX/NVPTX honours it directly; SPIR-V  >    needs a DenormFlushToZero execution mode, emitted separately). Default :preserve  >    matches the precise (:ieee) default and nvcc (-ftz=false).


---
### DEFVAR `*HARDWARE-PROFILES*`

  > Endeavor 130: upcased profile-name string -> normalized plist of the target's  >    capabilities/limits.  Populated by def-hardware-profile / register-hardware-profile.  >    Cleared per-compile by initialize-compiler (so profiles don't leak across files in  >    the in-process test runner); the current file's def-hardware-profile forms register  >    after that clear.


---
### DEFVAR `*REQUESTED-HARDWARE-PROFILE*`

  > Endeavor 130: profile name (string) requested via --hardware-profile, or NIL.  >    Resolved lazily against *hardware-profiles* by active-hardware-profile.


---
### DEFUN `%DROP-TERMINAL-IO-LOG-APPENDER`

  > Removes the root logger's plain CONSOLE-APPENDER, leaving the stderr one (BUG 122).  >    log4cl's `(log:config :sane :stream S level)` installs TWO root appenders: :SANE's console  >    appender, which writes to the dynamic value of *TERMINAL-IO*, and a TRICKY-CONSOLE-APPENDER on S.  >    In the crisp-compile executable *TERMINAL-IO* is the process's stdout, so above --log-level=off  >    every log line also landed in the IR stream (measured: 303 <INFO> lines on BOTH stdout and stderr  >    for 001/01).  Under `sbcl --script` *TERMINAL-IO* is not stdout, which is why no in-process run  >    ever showed it.  Logging belongs on stderr only.


---
### DEFUN `%RESET-GENSYM-COUNTER`

  > Sets *GENSYM-COUNTER* to *GENSYM-COUNTER-BASE*, so gensym-derived names in the output are the  >    same for every build and every position in a multi-compilation run (see src/globals.lisp).  >    On the first call of the process it first checks that the base exceeds every gensym the image  >    has already made; if not, it raises the base above them -- names stay unique, at the cost of  >    reproducibility -- and warns that *GENSYM-COUNTER-BASE* needs raising.


---
### DEFVAR `*MAY-DIE-FUNCTIONS*`

  > Endeavour 193.  Function name -> T for every function that may reach a die: directly, or by  >    calling one that may.  Filled by the Pass-1 scan (%193-compute-may-die-functions, multi-pass)  >    and by analysis (analyze-die-expression / analyze-function-call, both modes).  Such a function  >    gets the trailing die-flag parameter.


---
### DEFVAR `*DIE-MESSAGES*`

  > Endeavour 193.  Source location of a die -> its compile-time message string (or NIL).  >    Phase B turns these into the site table.


---
### DEFVAR `*DIE-SITES*`

  > Endeavour 193.  Per-module list of (site-id location message), newest first.  Site ids start  >    at 1; 0 in the die record means nobody died.


---
### DEFVAR `*DIE-FLAG-PTR*`

  > Endeavour 193.  While a may-die function's body is generated: the LLVM pointer to the thread's  >    i32 die flag (the kernel's entry alloca, or the function's trailing parameter).  NIL otherwise.


---
### DEFVAR `*193-FORM-SITES*`

  > Endeavour 193.  A list read from a .crisp file -> (FILE-NAMESTRING . LINE).  Weak, so it never  >    holds a form alive; filled only while *193-read-file* is bound.


---
### DEFVAR `*193-ENCLOSING-SITE*`

  > Endeavour 193.  (FILE . LINE) of the innermost form being analysed that came from a file.


---
### DEFVAR `*193-ENCLOSING-FORM*`

  > Endeavour 193.  The innermost form being analysed that came from a file (has a *193-form-sites* entry).


---
### DEFVAR `*193-LOCATION-SITES*`

  > Endeavour 193.  Under --runtime-checks: analysis location -> (FILE . LINE) of the innermost  >    enclosing source form, so a check placed at codegen can name its line.


---
### DEFVAR `*193-CHECK-SITE*`

  > Endeavour 193.  While a node that may emit a bounds check is generated: (LOCATION . MESSAGE).


---
### DEFVAR `*LOGGING-OUTPUT-ENABLED*`

  > Endeavour 193.  T when compiling with --logging-output (r-t-output and assert messages go to the  >    log).  Set by initialize-compiler; implies *runtime-checks-enabled*.


---
### DEFVAR `*LOGGING-SIZE-BYTES*`

  > Endeavour 193.  --logging-size: the bytes reserved for @__crisp_log (header included).


---
### DEFVAR `*LOG-SITES*`

  > Endeavour 193.  Per-module list of (site-id file line pieces location), newest first.  PIECES is  >    the message in order: compile-time strings, and a type keyword (:int :uint :long :ulong :float  >    :double) for each runtime value.


---
### DEFVAR `*193-LOG-MESSAGES*`

  > Endeavour 193.  Analysis location of a log message -> (PIECES FILE LINE).


---
### DEFUN `%193-DIE-SYMBOL-P`
- **Args**: `(SYM)`

  > Endeavour 193.  T when SYM names die (by name: user code is read in :crisp-language).


---
### DEFUN `%193-MAY-DIE-P`
- **Args**: `(NAME)`

  > Endeavour 193.  T when the function NAME may reach a die (see *may-die-functions*).  Under  >    --runtime-checks every function may: bounds checks are placed at codegen, after prototypes.


---
### DEFUN `%193-BODY-DIES-DIRECTLY-P`
- **Args**: `(BODY)`

  > Endeavour 193.  T when the SURFACE forms BODY contain (die ...) -- or, under --runtime-checks,  >    an r-t-assert / r-t-assert-0, which then expand to (unless test (die)).  A raw walk: no macro  >    expansion, because expanding Crisp macros in Pass 1 has side effects (scratch counters).  A die  >    that only a user macro produces is caught at analysis instead (analyze-die-expression), which  >    covers every case except a caller compiled BEFORE such a callee -- and that one fails loudly in  >    %193-call-flag-arg rather than miscompiling.


---
### DEFUN `%193-PARSE-SIZE`
- **Args**: `(TEXT)`

  > Endeavour 193.  "4M" / "512K" / "1G" / "65536" -> bytes.


---
### DEFUN `%193-LOG-CAPACITY-WORDS`

  > Endeavour 193.  Data words in the log: the size, less the 4-word header (at least 64).


---
### DEFPARAMETER `*220-BUILTIN-HANDLE-ALIASES-SOURCE*`

  > Endeavour 220.  The built-in in-XXXX / out-XXXX storage-handle aliases, as Crisp source.  Read in the  >    :crisp-language package and evaluated, they register exactly what the same forms in a user's file  >    would -- so a user's own (def-type in-vec ...) simply replaces one for that compile.


---
### DEFUN `%220-REGISTER-BUILTIN-HANDLE-ALIASES`

  > Endeavour 220.  Register the built-in in-vec / out-vec / in-mat / out-mat / in-cell / out-cell  >    templated aliases (*220-builtin-handle-aliases-source*).  initialize-compiler clears both alias  >    tables, so this runs after every clear.


---
### DEFUN `INITIALIZE-COMPILER`
- **Args**: `(&KEY (LOG-LEVEL OFF) (RUNTIME-CHECKS NIL) (DIFFERENTIATE NIL)
              (MATH-PRECISION IEEE) (FORCE-MATH-PRECISION NIL)
              (DENORMAL-HANDLING PRESERVE) (HARDWARE-PROFILE NIL)
              (LOGGING-OUTPUT NIL) (LOGGING-SIZE NIL))`

  > Initializes the compiler state.  >    Extended to clear *grid-functions* for def-grid-function support.  >    Endeavour 193: LOGGING-OUTPUT (--logging-output) implies RUNTIME-CHECKS; under DIFFERENTIATE the  >    log is off (the gradient kernels are compiled without it) but RUNTIME-CHECKS is honoured.  >    LOGGING-SIZE is the log's size in bytes (--logging-size, default 4M).  >    Endeavour 194: also forgets the function summaries (%194-clear-summaries).  >    Endeavour 220: registers the built-in in-/out- storage-handle aliases, which the reset cleared.  >    Endeavour 224: registers the built-in complex templates (%224-register-builtin-complex).


---
### DEFUN `%MODULE-USES-BFLOAT-P`
- **Args**: `(MODULE)`

  > Always NIL now.  >   >    Endeavour 155: Crisp no longer emits the LLVM `bfloat` TYPE at all — a bf16 cooperative matrix  >    is a 16-bit INTEGER matrix plus an operands-mask bit (see the bf16 header).  So no module needs  >    SPV_KHR_bfloat16, and requesting it is what the BMG driver refused to read.  >   >    Kept as a function rather than deleted because compile-to-spirv calls it, and because the day a  >    backend DOES want a real bfloat type this is the single place that decides.


---
### DEFUN `VALIDATE-SPV-BF16-COOP`
- **Args**: `(SPV-PATH)`

  > Endeavour 155 — assert a bf16 register tile reached the hardware in INTEL'S bf16 ENCODING.  >   >    That encoding is: A/B cooperative matrices with 16-BIT INTEGER components, an fp32 accumulator,  >    and NO SPV_KHR_bfloat16 (there is no bfloat type in the module to require it).  Verified  >    against what Intel's own bf16 joint_matrix kernel emits.  >   >    This rung previously asserted the opposite — a 16-bit FLOAT component and a declared  >    SPV_KHR_bfloat16 — which is the encoding this driver refuses.  The change is not a relaxation:  >    it is the same per-operand strictness applied to the correct target.


---
### DEFUN `%COOP-SPLIT-ORIGIN`
- **Args**: `(BUILDER ORIGIN)`

  > BISECTION STUB: always declines to split.


---
### DEFUN `%MODULE-USES-SUBGROUP-MMA-P`
- **Args**: `(MODULE)`

  > T if MODULE calls __spirv_SubgroupMatrixMultiplyAccumulateINTEL -- i.e. some kernel in it chose  >    the :xe-native lowering.  Mirrors %module-uses-2d-block-io-p exactly, and for the same reason:  >    the extension is requested only when it is used, so a kernel on the portable path does not oblige  >    the driver to support it.


---
### DEFUN `%MODULE-USES-SPLIT-BARRIER-P`
- **Args**: `(MODULE)`

  > T if MODULE calls either half of the INTEL split barrier.  >   >    Mirrors %module-uses-2d-block-io-p and %module-uses-subgroup-mma-p: the extension is requested  >    only when it is used, so a kernel that never splits does not oblige the driver to support it.


---
### DEFUN `%LL-USES-FP16-ATOMIC-FADD-P`
- **Args**: `(LL-PATH)`

  > T when the emitted .ll text at LL-PATH contains a HALF-typed `atomicrmw fadd`, which is what  >    requires SPV_EXT_shader_atomic_float16_add.  >   >    This is the gradient-scatter shape: a backward kernel accumulates into <input>_GRAD, whose  >    element type is the INPUT's, so differentiating any 16-bit kernel emits one of these.  >   >    Deliberately narrow -- all three of `atomicrmw`, `fadd` and `half` must appear on the SAME  >    line, which is how LLVM prints the instruction.  A module with fp32 atomics only answers NIL  >    and its flag list is unchanged.


---
### DEFVAR `*KERNEL-REGISTER-BUDGETS*`

  > BUG 135.  Kernel name -> (:max N :warn M) from (declare (max-registers N)) and  >    (declare (warn-max-registers M)).  A kernel with neither has no entry.


---
### DEFPARAMETER `*LAUNCH-BOUND-WORKGROUP-THRESHOLD*`

  > BUG 135.  Largest workgroup that cannot be refused at launch for its registers: 256 threads at  >    ptxas's default cap of 255 registers fit one compute unit's 65536.  Above this, a kernel with no  >    .maxntid can compile to something the GPU will not launch.


---
### DEFVAR `*MICROFLOAT-BLOCKS*`

  > Endeavour 206.  Block type name -> (:base B :scale S :accum A).  Rebuilt by each compile.


---
### DEFUN `%222-REGISTER-SOA-VECTOR-RECORD`

  > Endeavour 222 (D1, D5): registers the builtin soa-vector record template and its  >    system-generated bytes~ / footprint~, and footprint~ for tensor.  >    offset is in BYTES (the soa block's start in parent); start, length, pitch and stride are in  >    ELEMENTS.  :compact = offset 0, start 0, pitch = length, stride 1.


---
### DEFUN `%224-READ-PRELUDE`
- **Args**: `(RELATIVE)`

  > Endeavour 224: the top-level forms of the Crisp source file RELATIVE (to the crisp system), read  >    as a user file is -- standard readtable, *package* crisp-language.


---
### DEFPARAMETER `*224-COMPLEX-PRELUDE-FORMS*`

  > Endeavour 224: the forms of src/prelude/complex.crisp, read at load time.


---
### DEFPARAMETER `*225-FFT-PRELUDE-FORMS*`

  > Endeavour 225: the forms of src/prelude/fft.crisp (cis, twiddle, fft-butterfly, reverse-index),  >    read at load time.  Evaluated after complex.crisp, which they use.


---
### DEFUN `%224-REGISTER-BUILTIN-COMPLEX`

  > Endeavour 224: registers the built-in complex numbers -- the (complex T) struct template and its  >    function templates -- by evaluating *224-complex-prelude-forms*.  Templates compile nothing until  >    instantiated, so a kernel that does not use complex is unchanged.  The redefinition warnings for  >    the GEN- / -TYPE helper macros (each initialize-compiler redefines them) are muffled.  Then the  >    struct operator dispatch (%224-install-struct-operator-dispatch), which the reset un-did.  >    Endeavour 225: then the FFT building blocks, *225-fft-prelude-forms* -- templates too.


---
### DEFUN `%225-MODULE-USES-BITREVERSE-P`
- **Args**: `(MODULE)`

  > Endeavour 225: T if MODULE declares the llvm.bitreverse intrinsic (op-bit-reverse) -- used to add  >    --spirv-ext=+SPV_KHR_bit_instructions only when needed, as %module-uses-coop-matrix-p does for  >    its extension.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\enums.lisp`

### DEFMACRO `DEF-ENUMERATION`
- **Args**: `(NAME &REST SPECS)`

  > Defines a new enumeration type.  >    Usage: (def-enumeration address-space (:global 1) :local :private)


---
### DEFUN `IS-ADDRESS-SPACE?`
- **Args**: `(X)`

---
## File: `C:\Users\cperk\Documents\crisp-man\src\environment.lisp`

### DEFUN `PARSE-FUNCTION-DECLARATIONS`
- **Args**: `(PARAMS DECLARATIONS)`

  > Parses a function's declarations and returns its environment and return type.  >    Supports interleaved type syntax: ((p type)).  >    Post-processes return types to resolve parameterized brand applications.


---
### DEFUN `BIND-KEYWORD-ARGS`
- **Args**: `(FULL-ENV EXPLICIT-ARGS KEY-IDX NAME)`

  > Helper for resolve-argument-bindings. Handles &key argument parsing.  >    Returns (values active-env remainder-env error-message)


---
### DEFUN `INJECT-DEFAULTS`
- **Args**: `(REMAINDER-ENV DEFAULTS)`

  > Helper for resolve-argument-bindings. Generates bindings for missing parameters.


---
### DEFUN `RESOLVE-ARGUMENT-BINDINGS`
- **Args**: `(GENERIC-DEF EXPLICIT-ARG-TYPES)`

  > Resolves the active environment and default bindings for a generic instantiation.  >    Returns (values active-env injected-bindings error-message).


---
### DEFUN `%LAZY-VARIANT-LLVM-NAME`
- **Args**: `(VARIANT-NAME PARAM-TYPES)`

  > The LLVM function name generate-function-prototype (codegen.lisp) gives a non-entry function  >    named VARIANT-NAME with PARAM-TYPES: lower-cased, types appended with mangle-type-spec, and  >    - and ~ replaced by _.  Kept in step with that function by hand -- if the two ever disagree, the  >    memo below simply misses and the variant is generated again, which then collides loudly.


---
### DEFUN `%LAZY-VARIANT-ALREADY-GENERATED`
- **Args**: `(VARIANT-NAME PARAM-TYPES &OPTIONAL (LLVM-PARAM-TYPES PARAM-TYPES))`

  > BUG 090 (a).  The registered signature of VARIANT-NAME with (explicit) PARAM-TYPES if, and only if,  >    the CURRENT module already holds a DEFINED function for it; otherwise NIL.  Keyed on the module  >    itself rather than on compiler state, because the spec runner creates and disposes a module per  >    compile and a fresh compiler session per top-level form.  >   >    LLVM-PARAM-TYPES (176) are the types the LLVM name is mangled from: a variant that inherits implicit  >    scratch parameters is named with those types FIRST, exactly as any carrier function is.


---
### DEFUN `%BIND-DEFAULTS-TO-DEFAULT-SCRATCH`
- **Args**: `(FN-NAME INJECTED-BINDINGS)`

  > Endeavour 176.  INJECTED-BINDINGS ((param default-form) ...) with each make-scratch-* default that  >    Pass 1 registered for FN-NAME replaced by the implicit parameter itself, so the variant binds  >    the parameter to the scratch the caller passes instead of allocating its own.


---
### DEFUN `INSTANTIATE-GENERIC-FUNCTION`
- **Args**: `(GENERIC-DEF EXPLICIT-ARG-TYPES CONTEXT LOCATION)`

  > Instantiates a lazy generic function variant for the given argument types.


---
### DEFUN `%FIND-ENTRY-POINT-DECLARATION`
- **Args**: `(DECLARE-FORMS)`

  > Helper: Returns T if any declare form contains an entry-point declaration.


---
### DEFUN `%VALIDATE-KERNEL-RETURN-TYPE`
- **Args**: `(RETURN-TYPES)`

  > Helper: Validates that kernel return types are void. Signals error if non-void.


---
### DEFUN `%REGISTER-GENERIC-FUNCTION`
- **Args**: `(NAME PARAMS ENV RETURN-TYPES DECLARE-FORMS EXTRACTED-DEFAULTS
              KEY-IDX BODY LOCATION)`

  > Helper: Registers a generic function (with &optional or &key parameters) for lazy instantiation.


---
### DEFUN `%REGISTER-STANDARD-FUNCTION`
- **Args**: `(NAME ENV RETURN-TYPES DECLARE-FORMS LOCATION)`

  > Helper: Registers a standard function signature (eager registration).


---
### DEFPARAMETER `*UNOVERLOADABLE-OPERATORS*`

  > Operators with an *expression-analyzers* entry that never consults *function-table*.  analyze-expression  >    tries analyzers first, so a user def-function of one of these compiled and was then silently never  >    called.  Measured per operator in endeavour 202.  Accessors (~, X~) are absent on purpose: their  >    analyzers do look for overloads, and that is a feature.


---
### DEFUN `%REFUSE-OPERATOR-DEFINITION`
- **Args**: `(FORM LOCATION)`

  > Signals if FORM is a def-function of an operator the compiler lowers directly (endeavour 202).


---
### DEFUN `REGISTER-FUNCTION-SIGNATURE`
- **Args**: `(FORM LOCATION)`

  > Registers the signature of a def-function / def-kernel FORM in the environment.  >    Endeavour 177: also records a def-function's (declare (reduction-vjp f)) in *REDUCTION-VJPS* -- or clears  >    a stale entry, so in-process runs that redefine a function without it never see an old one.  >    Endeavour 224 (BUG 196): first instantiates the template struct instances FORM's declared types  >    name (%224-instantiate-signature-structs).


---
### DEFVAR `*KERNEL-DECLARED-SIGNATURES*`

  > Maps kernel names to their declared (high-level) parameter types, before explosion.


---
### DEFUN `REGISTER-OVERLOAD`
- **Args**: `(ALIAS REAL-NAME)`

  > Registers the signature(s) of `real-name` under `alias` to generic overloading/aliasing.


---
### DEFUN `INJECT-IMPLICIT-ARGUMENTS`
- **Args**: `(NAME EXPLICIT-ENV)`

  > Injects implicit arguments into the environment for carrier functions.  >    Types in *implicit-arg-map* are already in the correct form:  >    mangled symbols for tensors (no integers to mangle-type-spec),  >    canonical lists for cells (preserved for hoist metadata).  >   >    Endeavor 120: also stamps interprocedurally-inferred :uniform onto the  >    returned parameter-defs. Upgrade-only — it never downgrades a parameter  >    already marked :uniform by an explicit (declare (uniform ...)) or by  >    entry-point status, and it does not touch the stored function signature, so  >    call-site uniformity constraints are unaffected.


---
### DEFUN `SCAN-FOR-CARRIERS`
- **Args**: `(NAME BODY)`

  > Performs a single-pass look-ahead to detect if the function is a carrier.  >   >    This logic is ONLY executed in single-pass mode. It serves two purposes:  >    1. Early originator detection - finds make-scratch-cell BEFORE env is built  >    2. Upward carrier propagation - copies implicit args from callees to callers  >   >    In multi-pass mode, this analysis is handled by analyze-signatures-pass.


---
### DEFUN `DETECT-AND-REGISTER-IMPLICIT-TEMPLATE`
- **Args**: `(NAME EXPLICIT-ENV RETURN-TYPE PARAMS BODY DECLARATIONS)`

  > Detects if a function is an implicit template (e.g. has function-type args  >    or incomplete-type parameters), and if so registers it as a template and  >    returns T.  Otherwise returns NIL.  >   >    A type is treated as incomplete only if incomplete-type-p says so AND the  >    type is NOT a mangled/instantiated concrete struct (i.e. its name contains  >    an underscore AND has a registered struct definition).  Bare base names such  >    as PANTS and SHIRT have no underscore and remain eligible as implicit  >    template parameters even though they are in *crisp-structs*.


---
### DEFUN `%220-EXPAND-TEMPLATE-ALIAS-APPLICATION`
- **Args**: `(SPEC)`

  > Endeavour 220.  The expansion of SPEC, an application of a (templated) def-type such as  >    (in-vec float :compact): the alias body with its template parameters replaced by the leading  >    arguments, and any further arguments (extra keys, e.g. :cache :streaming) appended.  The same  >    expansion parse-type-specifier performs, kept unparsed so it can be written to the .metacrisp.


---
### DEFUN `%220-TEMPLATE-ALIAS-APPLICATION-P`
- **Args**: `(SPEC)`

  > Endeavour 220.  T if SPEC is an application of a def-type alias, e.g. (in-vec float :compact) or  >    (my-cell :address-space :local): a list headed by a non-keyword symbol registered in  >    *crisp-template-aliases*.  Storage-handle constructors (vector, cell ..) and struct types are not  >    aliases, so they never match.


---
### DEFUN `PARSE-TYPE-SPECIFIER`
- **Args**: `(SPEC)`

  > Parses a single type specifier, handling basic types, parameterized types,  >    function types like #'(int => int), and brand type applications like (token-t s).  >    Extended: (array T N) is returned as-is (not mangled) before the generic path.


---
### DEFUN `ANALYZE-RETURN-TYPE-FROM-SPEC`
- **Args**: `(FN-SPEC)`

  > Parses '(int int => int int)' and returns a list of types.


---
### DEFUN `ANALYZE-ENVIRONMENT-FROM-SPEC`
- **Args**: `(PARAMS FN-SPEC)`

  > Builds the environment from the signature. Returns (values env optional-start-index defaults-alist).


---
### DEFUN `ANALYZE-RETURN-TYPE-FROM-LIST`
- **Args**: `(DECLARATIONS)`

  > Finds and returns the return-type(s) from a (return-type ...) decl.


---
### DEFUN `ANALYZE-ENVIRONMENT-FROM-LIST`
- **Args**: `(PARAMS DECLARATIONS)`

  > Builds the environment from standard CL (type type-spec vars...) declarations.


---
### DEFUN `%VALIDATE-GRID-FUNCTION-RETURN-TYPE`
- **Args**: `(RETURN-TYPES)`

  > Validates that a grid function has a void return type.  >    Grid functions are void by definition; declaring a return type is an error.


---
### DEFUN `%224-SIGNATURE-TYPE-FORMS`
- **Args**: `(FORM)`

  > Endeavour 224: the declared parameter and return types of a def-function / def-kernel FORM, from  >    its (declare #'(types.. => ret)) or (declare (function (..))); NIL when it declares none.


---
### DEFUN `%224-INSTANTIATE-SIGNATURE-STRUCTS`
- **Args**: `(FORM)`

  > Endeavour 224 (BUG 196): instantiates every def-struct template instance (complex float) that  >    appears anywhere in FORM's declared types -- a parameter itself, or the element of a vector,  >    tensor, cell or soa-vector -- so its accessors exist when the body uses them.  An instance whose  >    parameters are not all known types (a template's own T) is left alone.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\errors.lisp`

### DEFPARAMETER `*UNSUPPORTED-FORM-HINTS*`

  > Common Lisp operator name -> what to write in Crisp instead.  Appended to the  >    unsupported-form error (ADV-007).  Endeavour 200: WHILE -- an author never writes an unbounded  >    loop; the compiler's own spin (sync-wait) is %while, which no user form names.


---
### DEFUN `%UNSUPPORTED-FORM-HINT`
- **Args**: `(FORM)`

  > The Crisp alternative for FORM's operator name, or NIL.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\globals.lisp`

### DEFVAR `*REGISTER-TILE-ELEMS*`

  > Endeavour 155: alist (SYM . ELEM) of the ELEMENT TYPE of every register tile / tile-ring bound  >    by the LET currently being exploded.  %emit-per-frag-block-load reads it so a load-tile  >    expansion walks the operand at ITS element type's native K (8 for a 32-bit operand, 16 for a  >    16-bit one) rather than at the profile's first shape.  Bound by %explode-register-tiles; NIL  >    elsewhere, in which case FLOAT is assumed — exactly the pre-155 behaviour.


---
### DEFVAR `*WARP-GRID*`

  > Endeavour 155: (GM . GN) warp grid of the LET currently being exploded, derived from its  >    accumulator register-tile's fragment grid and warp count, or NIL when there is no distributed  >    accumulator.  Read by the operand-slicing paths so A/B, C and the loads all agree on which warp  >    owns what.  Bound by %explode-register-tiles; NIL elsewhere, in which case operands are  >    allocated whole -- the pre-Step-2 behaviour.


---
### DEFCONSTANT `+LLVM-OPCODE-ADD+`

  > LLVMOpcode enum value for the integer Add instruction.


---
### DEFCONSTANT `+LLVM-OPCODE-MUL+`

  > LLVMOpcode enum value for the integer Mul instruction.


---
### DEFCONSTANT `+LLVM-OPCODE-SEXT+`

  > LLVMOpcode enum value for the SExt cast instruction.


---
### DEFCONSTANT `+SPIRV-EXECUTION-MODE-SUBGROUP-SIZE+`

  > SPIR-V ExecutionMode SubgroupSize.  Takes one literal operand: the required size.


---
### DEFPARAMETER `*KNOWN-MMA-LOWERINGS*`

  > Every MMA lowering NAME the compiler understands, whether or not a given backend implements it.  >   >    :coop-matrix  SPV_KHR_cooperative_matrix / the portable path.  Implemented; the default.  >    :xe-native    Intel Xe: inline-assembly DPAS + the Block2D address-payload load convention.  >                  NAMED but NOT YET IMPLEMENTED -- no profile lists it, so requesting it is refused  >                  with the profile's actual offering.  It is named here so the value type validates  >                  and so the intent is documented in one place.  >   >    A profile's :mma-lowerings is checked against this list, which turns a typo into an error at  >    def-hardware-profile time rather than a kernel that silently never selects its lowering.


---
### DEFVAR `*MMA-LOWERING*`

  > The MMA lowering in force while generating the current kernel's IR.  >   >    Bound per kernel by GENERATE-LLVM-IR from that kernel's (mma-lowering ...) declaration, which  >    the analyzer has already validated against the active hardware profile.  Defaults to  >    :coop-matrix so any code path reached outside a kernel -- and every existing kernel, which  >    declares nothing -- behaves exactly as before.


---
### DEFCONSTANT `+XE-NATIVE-OPERANDS-BF16+`

  > MatrixABf16 | MatrixBBf16 for SubgroupMatrixMultiplyAccumulateINTEL.


---
### DEFCONSTANT `+XE-NATIVE-OPERANDS-FP16+`

  > MatrixAFp16 | MatrixBFp16 for SubgroupMatrixMultiplyAccumulateINTEL.


---
### DEFVAR `*XE-NATIVE-OPERAND-ELEM*`

  > The element kind (:bf16 / :fp16) of the A/B fragments built so far in this kernel, or NIL.  >   >    Recorded by %coop-type-impl for :xe-native and read by %coop-mma-impl, which cannot recover it  >    from its own arguments -- see the header above.  Bound per kernel by GENERATE-LLVM-IR.


---
### DEFVAR `*SPLIT-BARRIER-DEPTH*`

  > How many split-barrier windows are open in the kernel currently being analysed, or NIL outside  >    one.  Bound per kernel by INTERNAL-DEF-FUNCTION and stepped by %ANALYZE-GPU-BUILTIN.  >   >    A counter rather than a flag so that nesting is DETECTED rather than silently tolerated: the  >    second :arrive sees a non-zero depth and refuses.


---
### DEFPARAMETER `*GENSYM-COUNTER-BASE*`

  > The value INITIALIZE-COMPILER gives *GENSYM-COUNTER*, making gensym-derived names in the  >    output independent of the build and of what was compiled before in the same process.  Must  >    exceed the counter's value at the first INITIALIZE-COMPILER; %RESET-GENSYM-COUNTER checks.


---
### DEFVAR `*GENSYM-BASE-CHECKED*`

  > T once %RESET-GENSYM-COUNTER has compared *GENSYM-COUNTER-BASE* against the image's own  >    gensym count (done on the first INITIALIZE-COMPILER of the process only).


---
### DEFVAR `*ACCUM-REGISTRY*`

  > (NAME-A . NAME-B) -> accumulator type symbol, filled by set-accum.  Keyed by symbol NAME so that a  >    type read through a handle cannot miss on its package (endeavour 202).  Cleared per compile.


---
### DEFVAR `*ACCUM-BASE-REGISTRY*`

  > Accumulator type NAME -> its base type symbol, for a single-operand set-accum.  Cleared per compile.


---
### DEFVAR `*QINT-ROLES*`

  > Type NAME -> (ROLE . TYPE-SYMBOL), ROLE being :base or :accum, for the types def-qint and  >    def-qint-product create.  Hand-built set-accum types are not here and keep the ordinary operators.  >    Cleared per compile.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hardware-profile.lisp`

### DEFPARAMETER `*HARDWARE-PROFILE-SCHEMA*`

  > Endeavor 130: canonical hardware-profile keys and their value types.  >   >    Endeavour 182 added :stream-occupancy-target -- MEASURED, threads per compute unit that a kernel  >    with a stream loop (loop-vector-stride) should target on this device.  On PTX it becomes launch  >    bounds (.maxntid + .minnctapersm = target / workgroup size), which sets ptxas's register budget.  >    Absent => no bound (ptxas's default, full occupancy).  H100 SXM: 1024 (half occupancy at 64  >    registers beat full occupancy at 32 for every streaming reduction, 2026-10-08).  >   >    :stream-bytes-in-flight (also 182, replacing 180's per-target constant) -- MEASURED, the bytes of loads  >    each thread should keep in flight in a stream loop; the loop-vector-stride unroll default is  >    BYTES / element size (capped at *stream-unroll-max-factor*).  Absent => no unroll default.  BMG: 16  >    (one 4-byte load per trip reaches 57% of the bus, 16 bytes 99%).  H100: absent -- LLVM's NVPTX  >    unroller and ptxas already unroll, and a hint would stop ptxas (180, D2).  >   >    Endeavour 161 added :wgmma-shapes, and it is a SEPARATE KEY rather than more entries in  >    :mma-shapes for a concrete reason.  :mma-shapes is FRAGMENT granularity -- (8 16 8) for Intel  >    XMX, (16 8 8) for NVIDIA mma.sync -- and roughly eighteen call sites read it as such,  >    including the register-tile fragment decomposition (%mma-fragment-mn) and %spv-mma-shape.  >    wgmma's (64 N K) is WARPGROUP granularity: M is 64 because a warpgroup is 128 threads, and N  >    runs to 256.  Mixing warpgroup triples into :mma-shapes would feed those dims to fragment math.  >   >    GRANULARITY IS A DIFFERENT AXIS FROM ELEMENT TYPE.  Endeavour 155 typed the ENTRIES, adding  >    the 4-list (half 8 16 16) beside the bare (8 16 8), because a triple alone cannot say what  >    element type it is a shape FOR.  A triple cannot say what LEVEL it describes either, and that  >    is what this key adds.  The entry GRAMMAR is deliberately reused unchanged -- the value type  >    is still :mma-shapes -- so %mma-shape-entry-dims and %mma-shape-for-elem apply verbatim and a  >    part may write (bfloat16 64 256 16) here exactly as it would there.  >   >    Both keys are OPTIONAL.  A profile that declares neither behaves precisely as before.  >   >    Endeavour 156 added :mma-lowerings -- the code-generation strategies this hardware can drive  >    its matrix engines with, most-preferred first.  Absent means (:coop-matrix), the portable  >    SPV_KHR_cooperative_matrix path every backend has had until now.  >   >    Endeavor 144 added two.  :max-registers-per-thread became :pos-int-or-modes (D4) -- a scalar  >    for a fixed per-thread allocation, or an ascending list of selectable modes for hardware whose  >    register file is a JIT-time choice.  :tile-visit-strip-width (Phase 1 revision) is the  >    MEASURED column-strip width for grouped tile-stride visit order on this machine; 1 or absent  >    means walk linearly.  It is deliberately a measured constant rather than a derived one -- see  >    the block comment in src/hardware-profile.lisp for the two-device data that refuted the  >    derivation.


---
### DEFUN `%HP-PARSE-SIZE`
- **Args**: `(V)`

  > Parse a size value into bytes: a positive integer, or a size-literal symbol  >    like 227KB / 50MB / 8GB / 2TB.  Returns the byte count, or NIL if unparseable.


---
### DEFUN `%HP-UNQUOTE`
- **Args**: `(V)`

  > Unwrap (quote X) -> X; otherwise return V unchanged.


---
### DEFUN `%HP-3-POS-INTS-P`
- **Args**: `(X)`

  > T if X is a list of exactly 3 positive integers.


---
### DEFUN `%HP-MMA-SHAPE-ENTRY-P`
- **Args**: `(X)`

  > T if X is a legal :mma-shapes entry: an untyped (M N K) triple of positive integers, or a  >    TYPED (ELEM M N K) 4-list whose first element is a symbol naming the element type.  >   >    Endeavour 165.  Mirrors what %mma-shape-entry-dims / %mma-shape-entry-type already accept on  >    the READ side; before this the writer side rejected the typed form the reader understood.


---
### DEFUN `%HP-VALIDATE-VALUE`
- **Args**: `(PROFILE-NAME KEY TYPE RAW)`

  > Validate/normalize RAW for KEY of TYPE.  Signals a clear compile error on a  >    malformed value; returns the normalized value (sizes in bytes, lists unquoted).  >   >    Endeavor 144 (D4): :pos-int-or-modes accepts a positive integer OR a list of  >    positive integers in STRICTLY ASCENDING order (selectable register-file modes;  >    ascending so 'first' is the default mode and 'last' is the largest).


---
### DEFUN `%HP-REGISTER-MODES`
- **Args**: `(&OPTIONAL (PROFILE (ACTIVE-HARDWARE-PROFILE)))`

  > Endeavor 144 (D4): the active profile's :max-registers-per-thread as an ascending  >    LIST of selectable per-thread register allocations.  A scalar becomes a one-element  >    list, so every consumer can treat the value uniformly.  NIL when no profile is  >    active or the key is absent.


---
### DEFUN `%HP-REGISTERS-PER-THREAD-DEFAULT`
- **Args**: `(&OPTIONAL (PROFILE (ACTIVE-HARDWARE-PROFILE)))`

  > The DEFAULT per-thread register allocation (the first / smallest selectable mode),  >    or NIL.  This is what a plain fit-check should measure against — it is what the  >    kernel gets unless a larger mode is deliberately selected.


---
### DEFUN `REGISTER-HARDWARE-PROFILE`
- **Args**: `(NAME PROPLIST)`

  > Endeavor 130 Phase 0: parse, validate, and register a hardware profile.  >    Unknown key -> error; malformed value -> error; duplicate key within one  >    profile -> error; missing keys are fine (a partial profile is valid).  Keyed in  >    *hardware-profiles* by the upcased profile name (package-agnostic).


---
### DEFUN `ACTIVE-HARDWARE-PROFILE`

  > Resolve the requested hardware profile (--hardware-profile) to its normalized  >    plist, or NIL if none was requested.  Errors if a profile was requested but is  >    not registered (a typo'd flag, or a name no def-hardware-profile defines).


---
### DEFUN `%HP-LOCAL-SIZE-DIMS`
- **Args**: `(LOCAL-SIZE-DECL)`

  > Extract concrete (X Y Z) workgroup dims from a (local-size :set-to <val>) decl,  >    normalizing a scalar or short list to three dims.  Returns NIL when the local  >    size is not compile-time-known (:derive-from / :strategy / absent), in which  >    case profile bounds can't be checked.


---
### DEFUN `%HP-CHECK-WORKGROUP-BOUNDS`
- **Args**: `(KERNEL-NAME LOCAL-SIZE-DECL PROFILE)`

  > Endeavor 130 Phase 1: when PROFILE is active and the local size is  >    compile-time-known, error if the workgroup exceeds the profile's  >    :max-total-threads-per-block or any :max-work-group-dims axis.  Missing keys are  >    skipped (a partial profile simply checks less).


---
### DEFUN `%HP-SCRATCH-ELEM-BYTES`
- **Args**: `(ELEM-TYPE)`

  > Bytes per scratch element for the profile's shared-memory bound check.  >   >    64-bit -> 8, 16-bit -> 2, 8-bit -> 1, everything else -> 4.  Unknown types keep 4, the  >    historical behaviour, so a type this table has not met is bounded exactly as it always was.


---
### DEFUN `%HP-KERNEL-SHARED-BYTES`
- **Args**: `(KERNEL-NAME)`

  > Total local (shared) memory bytes a kernel reserves, summed from its implicit  >    scratch signature (matching the hoist's `(* (expt size-expr rank) elem-bytes)`).  >    Returns the byte total, or NIL if any local scratch size is not a compile-time  >    integer (then the bound can't be checked and is skipped).  >   >    Endeavour 162: re-appended UNCHANGED, purely so it recompiles against the widened  >    %hp-scratch-elem-bytes ftype (which now yields 2 for 16-bit elements).


---
### DEFUN `%HP-CHECK-SHARED-MEMORY`
- **Args**: `(KERNEL-NAME PROFILE)`

  > Endeavor 130 Phase 2: error if KERNEL-NAME's local/shared memory exceeds the  >    profile's :max-shared-memory-per-block.  Skipped if the profile omits that key or  >    the total isn't compile-time-known.


---
### DEFPARAMETER `*SLM-HIGH-WATER-FRACTION*`

  > Endeavor 144 Phase 5: warn when a kernel's local/shared memory reaches this fraction of the  >    profile's :max-shared-memory-per-block.  Above it, SLM (not registers) is what caps resident  >    blocks per compute unit, which is worth saying out loud.  Below it the utilization is only  >    logged.


---
### DEFUN `%HP-REPORT-SHARED-MEMORY`
- **Args**: `(KERNEL-NAME PROFILE)`

  > Endeavor 144 Phase 5: report KERNEL-NAME's local/shared memory against the profile cap.  >   >    Reports utilization; does NOT choose a ring depth or tile size.  Returns the byte total, or  >    NIL when the profile omits the cap or the total is not compile-time-known (symbolic scratch  >    sizes).


---
### DEFUN `%HP-CHECK-ALL-SHARED-MEMORY`

  > Endeavor 130 Phase 2: after a module compiles (all signatures, incl. implicit scratch,  >    finalized), validate every kernel's local memory against the active hardware profile.  >   >    Endeavor 144 runs three further per-kernel reports from this same end-of-module hook:  >    the SPV register-mode decision (Phase 4), SLM utilization (Phase 5), and register-limited  >    occupancy (Phase 3).  >   >    NOTE FOR THE SRC PATCH: in src/ these belong as their OWN calls in compile-module (after  >    %hp-check-all-shared-memory, analysis/core.lisp:424); they are folded in here only so the  >    overlay need not redefine compile-module.


---
### DEFUN `%HP-SELECTED-REGISTERS-PER-THREAD`

  > Endeavor 144 Phase 4: the largest register allocation any kernel in this module needs  >    (from *kernel-register-mode*), or NIL if no kernel selected one.  MAX because IGC's  >    register-file mode is a per-MODULE build flag, so the module must satisfy its most  >    demanding kernel.


---
### DEFUN `%HP-SERIALIZE-ACTIVE-PROFILE`
- **Args**: `(STREAM)`

  > Emit the active hardware profile (the one --hardware-profile / a topology named)  >    as a top-level metacrisp form, keeping its name.  Values are the normalized  >    (already-parsed) form: sizes in bytes, lists resolved.  Emits nothing when no  >    profile is active.  >   >    Endeavor 144 Phase 4: also emits :selected-registers-per-thread — the per-thread  >    register allocation the compiler chose for this module (see  >    %hp-selected-registers-per-thread).  It is a DERIVED value, not a user-supplied profile  >    key, so it is written only here and never accepted by register-hardware-profile.


---
### DEFUN `%HP-REPORT-REGISTER-OCCUPANCY`
- **Args**: `(KERNEL-NAME PROFILE)`

  > Endeavor 144 Phase 3: report how many blocks of KERNEL-NAME fit on one compute unit, as  >    limited by REGISTERS.  >   >      blocks/CU = :max-registers-per-cu / (registers-per-thread * threads-per-block)  >   >    Skipped unless the profile supplies :max-registers-per-cu, the kernel reserved registers, and  >    local-size is compile-time known.  Warns only at 1 block/CU — the case where there is no  >    second block to hide memory stalls behind.  >   >    Counts DISTINCT explicit reservations (fragments per site, wgmma accumulators per shape) —  >    never the final ptxas allocation, which can only be larger.


---
### DEFUN `%HP-MMA-LOWERINGS`
- **Args**: `(PROFILE)`

  > The lowerings PROFILE offers, most-preferred first.  Absent means (:coop-matrix) -- the portable  >    path every backend has had until now, which keeps every existing profile valid and unchanged.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hoist-cuda\main.lisp`

### DEFVAR `*MMA-SWIZZLE-DESCRIBES*`

  > Endeavor 140 (col-major B): tensor names (strings) feeding a :128b + :col-major swizzle descriptor  >    (wgmma's B).  Such a matrix must be K-CONTIGUOUS in global memory (the wgmma descriptor reads SMEM  >    directly), so the generated harness emits col-major (dim-0 contiguous) strides for it.  Populated by  >    emit-kernel-args pre-scanning the sig; consumed by %cuda-emit-tensor-arg.  Gated on swizzle-fed +  >    col-major so 137/138's nominal :col-major (mma.sync, row-major SMEM) path is untouched.


---
### DEFUN `%MMA-PARSE-ARGS`
- **Args**: `(ARGS)`

  > Return (values metacrisp-path (M N K)-or-NIL scale), extracting --mma-test=M,N,K and an optional  >    --mma-scale=S flag.  --mma-bench and its --grid-tile were RETIRED on 2026-10-16: matmul benchmarks  >    are measured by the reviewed fixture (benchmarks/matmul/crisp/bench_harness.cu), never by a  >    per-kernel generated harness, so both flags are refused by name rather than mistaken for the path.


---
### DEFUN `MAIN`

  > Entry point for crisp-hoist-cuda.exe.  Endeavor 134: accepts --mma-test=M,N,K.


---
### DEFUN `EMIT-CUDA-DVEC-OSTREAM-OPERATORS`
- **Args**: `(STREAM DVEC-TYPES)`

  > Emit operator<< free functions for device vector types.  >    Unlike the L0 hoist, does NOT emit struct definitions since CUDA already  >    provides them via <cuda.h>.


---
### DEFUN `%CUDA-CLUSTER-GRID-FIXUP-STRING`
- **Args**: `(DISPATCH-INFO)`

  > The C++ that reconciles the computed grid with the cluster shape, or "" when the  >    kernel has no cluster.  >   >    :strided pads the grid up (the tile-stride loop covers every tile, so surplus  >    blocks simply find nothing to claim); :exact refuses, because it has no stride loop  >    and so can neither pad (blocks with no tile) nor truncate (skipped tiles).  >   >    The driver rejects a non-divisible grid per axis with CUDA_ERROR_INVALID_CLUSTER_SIZE  >    -- measured on H100 PCIe / CUDA 12.4, see 00-verification-findings.md -- so doing  >    nothing is not an option.


---
### DEFUN `GENERATE-CUDA-LAUNCHER`
- **Args**: `(METACRISP-PATH)`

  > Generate CUDA Driver API C++ launcher code from metacrisp file.  >    Endeavor 152: also threads :effective-cluster-size (what codegen actually built,  >    NOT what the source declared) into dispatch-info, so the launch can enforce the  >    driver's grid-divisibility requirement.


---
### DEFUN `EMIT-PREAMBLE`
- **Args**: `(STREAM METACRISP-PATH KERNEL-NAME OUTPUT-NAME)`

  > Generate C++ file preamble comment.


---
### DEFUN `EMIT-INCLUDES`
- **Args**: `(STREAM)`

  > Generate C++ includes for CUDA Driver API.


---
### DEFUN `EMIT-TYPEDEFS`
- **Args**: `(STREAM ALIASES)`

  > Generate C++ typedef declarations from type aliases.


---
### DEFUN `EMIT-STRUCTS-BASE`
- **Args**: `(STREAM STRUCTS)`

  > Generate C++ struct definitions from metadata (mirrors L0 hoist).  >   >    Endeavour 208: emit-structs (below) wraps this; it skips records with tensor members.


---
### DEFUN `EMIT-STRUCTS`
- **Args**: `(STREAM STRUCTS)`

  > Endeavour 208 phase 4 wrapper: a record with a TENSOR member (a def-microfloat-block's codes and  >    scales, or any record of handles) has no C spelling, and D-206-1 keeps it out of kernel  >    signatures, so the host never needs it: it is skipped.  The rest go to the original.


---
### DEFUN `EMIT-HELPERS`
- **Args**: `(STREAM)`

  > Generate C++ helper: read PTX file and CUDA error checking.


---
### DEFVAR `*CUDA-WG-SIZE*`

  > Endeavour 175: the DECLARED workgroup size (total threads) for the kernel currently being  >    emitted, or NIL when no (local-size :set-to ...) was declared.  Bound per kernel by EMIT-MAIN.


---
### DEFUN `%CUDA-SCRATCH-WARP-SIZE`

  > Lanes per warp for scratch sizing on NVIDIA: always 32.  >   >    DELIBERATELY NOT the active profile's :simd-width, and this is a correctness point rather than a  >    simplification.  The compiler's %173-warp-size -- the value the KERNEL computes its warp count  >    from -- short-circuits to 32 whenever the target is :ptx, on the grounds that NVIDIA's warp has  >    been 32 lanes on every part ever shipped; :simd-width describes the SPIR-V subgroup width a  >    driver would otherwise choose.  >   >    So reading :simd-width here would desync the host from the kernel in exactly the case 173 calls  >    out: --hardware-profile=bmg with --ir-target=ptx, which a dual-backend spec produces.  The  >    kernel would compute ceil(wg/32) warps while the host sized the buffer for ceil(wg/16) -- twice  >    as many slots, and a reduction reading the tail would find garbage.  Mirroring the PTX branch  >    keeps the two in step by construction.  >   >    If a future NVIDIA part ever ships a warp that is not 32, this and %173-warp-size's PTX branch  >    must change TOGETHER.


---
### DEFUN `%CUDA-SCRATCH-SYMBOLIC-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > T when SIZE-EXPR is a symbolic (keyword) scratch size rather than a concrete extent.


---
### DEFUN `%CUDA-RESOLVE-SYMBOLIC-SIZE`
- **Args**: `(SIZE-EXPR PARAM-NAME)`

  > The integer element count for a symbolic rank-1 scratch size, from the DECLARED geometry.  >    Errors with an explanation rather than guessing when the geometry is not declared.


---
### DEFUN `%CUDA-DECLARED-WG-SIZE`
- **Args**: `(DISPATCH-INFO)`

  > Total declared threads per workgroup from DISPATCH-INFO, or NIL when no compile-time local-size  >    was declared.  Reads (local-size :set-to ...) exactly as %emit-launch-base does, so the scratch  >    size and the block size cannot disagree about what the workgroup is.


---
### DEFUN `EMIT-KERNEL-RESOURCE-REPORT`
- **Args**: `(STREAM)`

  > Endeavour 186 (BUG 124): emit C++ that prints the loaded kernel's registers per thread and local  >    memory per thread, as the CUDA driver reports them (cuFuncGetAttribute NUM_REGS /  >    LOCAL_SIZE_BYTES) -- the same numbers as `ptxas -v`, but measured where the kernel actually runs,  >    so it needs no ptxas on the build machine and reflects the target GPU.  >   >    A non-zero local size is flagged.  It is a register SPILL or a stack-resident local array, and it  >    is invisible from Crisp: measured on an H100, (occupancy-target 2048) capped a vector add at 32  >    registers, ptxas spilled 72 B, and the kernel ran 25% slower.  Crisp cannot know the count before  >    ptxas runs, so the launcher reports it on every run.


---
### DEFUN `%EMIT-MAIN-BASE`
- **Args**: `(STREAM KERNEL-NAME PTX-PATH DECLARED-SIG ALIASES RECORDS
              &OPTIONAL DISPATCH-INFO COMPUTE-UNITS)`

  > Generate C++ main function for CUDA Driver API launcher.  > COMPUTE-UNITS, when non-NIL, is the active hardware profile's :compute-units and  > overrides the runtime SM-count query in the grid-size heuristic.


---
### DEFUN `EMIT-MAIN`
- **Args**: `(STREAM KERNEL-NAME PTX-PATH DECLARED-SIG ALIASES RECORDS
              &OPTIONAL DISPATCH-INFO COMPUTE-UNITS)`

  > Binds the declared workgroup size for the symbolic scratch resolvers, then emits via  >    %EMIT-MAIN-BASE.  >   >    Bound HERE because both resolution points run inside that call -- emit-kernel-args for the  >    extents, compute-total-shared-bytes for the dynamic-shared blob total -- so one binding covers  >    both and they cannot disagree about what the workgroup is.  >   >    Split base-plus-wrapper rather than wrapping the 40-line body in a LET, which is the same shape  >    EMIT-LAUNCH / %EMIT-LAUNCH-BASE already use a few hundred lines down.


---
### DEFUN `EMIT-CUDA-INIT`
- **Args**: `(STREAM)`

  > Emit CUDA Driver API initialization.  The context is the device's PRIMARY context  >    (cuDevicePrimaryCtxRetain + cuCtxSetCurrent), not cuCtxCreate: CUDA 13's cuda.h maps cuCtxCreate  >    to cuCtxCreate_v4, which takes a CUctxCreateParams* as well, so the 12.x three-argument call no  >    longer compiles (Colab, 2026-11-15).  The primary-context calls are the same in every CUDA since 7,  >    and it is the context the CUDA runtime and PyTorch use.


---
### DEFUN `%CUDA-HK-BLOCK-DIMS`
- **Args**: `(DISPATCH-INFO)`

  > (X Y): the block size %emit-launch-base launches with (local-size :set-to, else 1).


---
### DEFUN `%CUDA-HK-LAUNCH-CHECK-BLOCK`
- **Args**: `(N-PARAMS BLOCK SHARED-BYTES)`

  > main()-scope C++ inserted just before the launch lambda (see the header above).


---
### DEFUN `%CUDA-HK-REWRITE`
- **Args**: `(TEXT DISPATCH-INFO)`

  > The source-mode rewrite of a generated CUDA launcher's TEXT (see the header above).  The shared  >    byte count is read from the launch lambda the hoist emitted (`          <N>, 0,` before  >    `kernelParams, nullptr);`), so the check compares against exactly what it would launch with.


---
### DEFUN `EMIT-MODULE-LOADING`
- **Args**: `(STREAM PTX-PATH)`

  > Emit PTX module loading via cuModuleLoadData (JIT).  >    Endeavour 190: under --hoist-kernel=source the PTX comes from the compile API at run time.


---
### DEFUN `%CUDA-EMIT-PTX-FILE-LOAD`
- **Args**: `(STREAM PTX-PATH)`

  > The ordinary (--hoist-kernel=file) launcher: read the .ptx from PTX-PATH and cuModuleLoadData it.


---
### DEFUN `%HOIST-ELEM-TYPE-BYTES`
- **Args**: `(ELEM-STR)`

  > Bytes occupied by one element of the C++ type named ELEM-STR.  >   >    The canonical width table for the CUDA hoist's sizer AND emitters, which must agree:  >    %cuda-shared-layout computes the launch request and the per-tile offsets from the same  >    numbers, and BUG 046 was exactly the divergence that results when they do not.  >    Unknown types keep the historical 4, so a type this table has not met is sized as before.  >    Endeavour 208: unsigned char -- what crisp-type-to-cpp-type gives for uchar -- was missing, so every  >    uchar scratch tile was sized 4 bytes per element (found when a block-scaled ring asked for 648 KB).  >    Endeavour 224: a host struct (a vector / tensor of structs) is sized from its members.


---
### DEFUN `%CUDA-LOCAL-PARAM-BYTES`
- **Args**: `(PARAM PARAM-TYPE)`

  > Bytes of dynamic shared memory one LOCAL param occupies, or NIL if it occupies none.  >    Returns a second value, :tensor or :cell, naming which region it belongs to.  >   >    The element-size rule mirrors the one the emitters use, deliberately: this function  >    exists so the sizer and the emitters cannot disagree, which is only true if it computes  >    what they compute.  Endeavour 162: both now call %hoist-elem-type-bytes, so a 16-bit  >    element is sized at 2 bytes instead of 4.


---
### DEFCONSTANT `+CUDA-SHARED-TENSOR-ALIGN+`

  > Endeavour 226: the byte boundary every LOCAL scratch TENSOR starts on in the dynamic shared window.  >    The PTX kernel entry ASSUMES it (crisp.compiler::*226-shared-tensor-align*, which must not exceed it),  >    so LLVM may merge a (complex float)'s two halves into one 64-bit access; the C API's crisp_launch lays  >    tensors out by the same rule.


---
### DEFUN `%CUDA-SHARED-TENSOR-OFFSET`
- **Args**: `(RUNNING)`

  > Endeavour 226: the offset of the next LOCAL scratch tensor when the tensors before it end at RUNNING  >    bytes: RUNNING rounded up to +cuda-shared-tensor-align+.


---
### DEFUN `%CUDA-SHARED-LAYOUT`
- **Args**: `(DECLARED-SIG ALIASES)`

  > THE single source of truth for the CUDA hoister's dynamic-shared layout.  >   >    Returns (values TENSOR-BYTES CELL-BASE TOTAL-BYTES).  Scratch tensors are packed from  >    offset 0 exactly as BUG 034 laid them out; cells follow, starting at CELL-BASE.  >    Endeavour 226: each tensor starts on a 16-byte boundary (%cuda-shared-tensor-offset); TENSOR-BYTES is  >    where the last one ends.  >   >    CELL-BASE is rounded up to 8 so a double or int64 cell lands naturally aligned even  >    when the tensors ahead of it total an odd multiple of 4.  TOTAL-BYTES includes that  >    padding -- the launch must request every byte the kernel can address, and it is exactly  >    this kind of quiet divergence between size and offsets that BUG 046 was.


---
### DEFUN `COMPUTE-TOTAL-SHARED-BYTES`
- **Args**: `(DECLARED-SIG ALIASES)`

  > Sum up all local-memory tensor byte-sizes for the sharedMemBytes launch param.  >   >    BUG 046: now delegates to %cuda-shared-layout so the number requested at launch and the  >    offsets handed to the kernel are computed ONCE, by the same code.


---
### DEFVAR `*CUDA-SHARED-CELL-OFFSET*`

  > Running byte offset for LOCAL scratch CELLS, which live above the scratch tensors.  >    Set per kernel by the emit-kernel-args wrapper from %cuda-shared-layout; bumped by  >    %cuda-emit-cell-arg.  BUG 046 -- before this existed every cell sat at offset 0 and  >    silently overwrote the first tile.


---
### DEFUN `%CUDA-EMIT-CELL-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR IS-LOCAL ALIASES
              ARG-INDEX)`

  > BUG 046: a LOCAL cell now draws a DISTINCT shared-memory offset from  >    *cuda-shared-cell-offset* instead of hard-coding 0 on top of the first scratch tile.  >    The GLOBAL branch is untouched.  >   >    Endeavour 162: the LOCAL branch's offset advance uses the element's TRUE width.  It had a  >    live divergence -- BYTESIZE advanced the offset by count*4 while the very next line handed the  >    kernel `count * sizeof(uint16_t)` = count*2.  Those agreed only for 4-byte types.


---
### DEFUN `%CUDA-SCRATCH-DIMS`
- **Args**: `(SIZE-EXPR RANK PARAM-NAME)`

  > Per-dimension extents for a scratch tensor.  :size-expr may be a scalar (a SQUARE  >    tensor: all RANK dims equal it — e.g. make-scratch-matrix float 4 -> 4x4), a LIST  >    of RANK integers (a non-square tensor — e.g. make-scratch-matrix float (16 8)), or —  >    at rank 1 only — a SYMBOLIC keyword size resolved from the declared geometry.  >   >    175: rank > 1 is refused for a symbolic size.  It names ONE length, and the scalar rule below  >    would make a SQUARE tensor of that size in every dimension — for a workgroup-derived size that  >    is wg^rank elements of shared memory (64^3 = 262144 for a 64-thread group), which is never what  >    anyone meant.  The existing rank-3 uses in 074/01 and 074/03 never reached a hoist run to find  >    this out.


---
### DEFVAR `*CUDA-SHARED-SCRATCH-OFFSET*`

  > Running byte offset into the kernel's dynamic shared memory, assigned to each  >    LOCAL scratch tile in turn so multiple tiles do not alias.  Reset per kernel in  >    emit-kernel-args.


---
### DEFUN `%CUDA-EMIT-LOCAL-SCRATCH-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

  > Endeavour 162: BYTESIZE and the running shared offset now use the element's TRUE width, so a  >    16-bit scratch tile occupies half what it did.  Every other line is unchanged.


---
### DEFVAR `*CUDA-DEFERRED-SCRATCH*`

  > Endeavour 181.  C++ blocks (strings, newest first) that size and allocate :match-num-workgroups global  >    scratch, held back by the argument walk and injected by emit-launch once the grid is final.


---
### DEFUN `%CUDA-GLOBAL-SIZE-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > Endeavour 201.  T when SIZE-EXPR is the symbolic :match-global-size (one element per thread in the  >    grid -- a look-back-scan's status words).


---
### DEFUN `%CUDA-NUM-WORKGROUPS-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > T when SIZE-EXPR is sized by the grid: the symbolic :match-num-workgroups (181) or :match-global-size  >    (201, the grid times the declared workgroup size).  Both are deferred to the launch anchor.


---
### DEFUN `%CUDA-EMIT-NUM-WORKGROUPS-SCRATCH-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE ARG-INDEX SIZE-EXPR)`

  > Endeavour 181.  A rank-1 GLOBAL scratch vector of :size-expr :match-num-workgroups -- one element per  >    workgroup -- is sized by the GRID, which the launcher may compute at run time.  kernelParams[] holds  >    ADDRESSES and cuLaunchKernel reads them at launch, so the six host variables are only DECLARED here and  >    *cuda-deferred-scratch* gets the block that sizes, allocates and zeroes the buffer; emit-launch injects  >    it before the launch lambda.  Returns (values next-index arg-names) like the concrete path.  >   >    Endeavour 201: under :match-global-size (SIZE-EXPR) the length is the grid times the DECLARED workgroup  >    size, baked in as a number -- the launch's block dimensions are baked the same way.


---
### DEFUN `%CUDA-EMIT-GLOBAL-SCRATCH-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

---
### DEFVAR `*208-MF-ROLES*`

  > Endeavour 208 phase 4.  While a kernel's args are emitted under --mma-test: alist of parameter name  >    (string) -> :a / :b, the rank-2 inputs in signature order (the harness's role rule), so a scales  >    vector knows its matrix's role wherever it sits in the signature.


---
### DEFVAR `*208-MF-PARAMS*`

  > Endeavour 208 phase 4.  Alist of block-matrix parameter name (C spelling) -> plist (:epb ..), filled  >    as their args are emitted; the tensor-map encoder uses the byte-space variables of these.


---
### DEFUN `%CUDA-EMIT-TENSOR-ARG-BASE`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR ARG-INDEX
              DISPATCH-INFO)`

  > Endeavour 208: %cuda-emit-tensor-arg (below) wraps this; block codes and scales get their own allocations.


---
### DEFUN `%CUDA-EMIT-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR ARG-INDEX
              DISPATCH-INFO)`

  > Endeavour 208 phase 4 wrapper: under --mma-test, a block matrix or its scales vector (:microfloat in  >    the metadata) is emitted by %208-emit-mf-codes-arg / %208-emit-mf-scales-arg; anything else by the  >    original.


---
### DEFUN `%CUDA-EMIT-SOA-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME ARG-INDEX)`

  > Endeavour 222: emit the 7 kernel arguments of a soa-vector parameter -- PTR, BYTE_SIZE,  >    OFFSET (bytes), START, LENGTH, PITCH, STRIDE -- over ONE device buffer of footprint bytes.  >    The harness view is compact (offset 0, start 0, pitch = length = 4, stride 1), also for a  >    :strided parameter, as for a tensor.  Every member's field array is filled with 0 .. 3.  >    The layout comes from the declared entry's :soa-layout, through the C++ lambda  >    NAME_field_start (src/hoist/common.lisp).  Returns (values next-arg-index arg-names alloc).


---
### DEFUN `%CUDA-EMIT-STRUCT-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE ALIASES ARG-INDEX)`

---
### DEFUN `%CUDA-EMIT-RECORD-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE RECORDS ALIASES ARG-INDEX)`

---
### DEFUN `%CUDA-EMIT-SCALAR-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

---
### DEFUN `%CUDA-TENSOR-MAP-DATA-TYPE`
- **Args**: `(ELEM-TYPE)`

  > Maps a Crisp element type to the CU_TENSOR_MAP_DATA_TYPE_* enum for cuTensorMapEncodeTiled.  >    Endeavour 159: 16-bit operands included -- TMA is descriptor-driven and encodes f16/bf16  >    directly.


---
### DEFUN `%CUDA-EMIT-TENSOR-MAP-ENCODE-BASE`
- **Args**: `(STREAM PARAM)`

  > Endeavor 137 Phase 2b.3 + 140 Step 3: emit the host cuTensorMapEncodeTiled for a :kind :tensor-map  >    descriptor STRAIGHT INTO <name>, the CUtensorMap forward-declared at the descriptor's ABI slot.  >    Endeavour 210 (option B): the kernel takes it BY VALUE as a __grid_constant__ parameter, so  >    kernelParams[i] = &<name> and there is no device copy (option A's cuMemAlloc + cuMemcpyHtoD).  References the DESCRIBED tensor's  >    already-emitted host variables (<d>_ptr, <d>_ext<k>, <d>_str<k>).  >      - Swizzle from (getf param :swizzle): :128b -> CU_TENSOR_MAP_SWIZZLE_128B (wgmma), else NONE.  >      - Layout: a 128B-swizzle col-major describes (wgmma's B) has K contiguous, so gdim = extents  >        in-order and gstride = the outer (N) stride.  Otherwise the row-major reversal (extents reversed,  >        gstride = dim-0 stride), matching the nvcc-verified H100 reference.  Gated on :128b so the  >        battle-tested 137/138 :none col-major path (symmetric tiles) is untouched.  >   >    Endeavour 208: %cuda-emit-tensor-map-encode (below) wraps this; a block operand's map uses its byte extents.


---
### DEFUN `%CUDA-EMIT-TENSOR-MAP-ENCODE`
- **Args**: `(STREAM PARAM)`

  > Endeavour 208 phase 4 wrapper: a descriptor of a block matrix is encoded over BYTES -- UINT8, the  >    K-contiguous extent divided by codes-per-byte (<d>_bext / <d>_bstr) -- so the codes tile's 128-byte  >    box is 256 fp4 or 128 fp8 codes.  The original emits it, with the byte variables in place of the  >    element ones.


---
### DEFUN `%EMIT-KERNEL-ARGS-BASE`
- **Args**: `(STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)`

  > Emit host-side variable declarations and fill the kernelParams[] array.  >    Returns a list of allocation plists for readback.  >    Bug 034: resets *cuda-shared-scratch-offset* so each kernel's LOCAL tiles get  >    distinct, non-overlapping shared-memory offsets.  >    Endeavor 140 (col-major B): pre-scans the sig for swizzle-fed col-major tensors into  >    *mma-swizzle-describes* so %cuda-emit-tensor-arg emits K-contiguous strides for wgmma's B.


---
### DEFUN `EMIT-KERNEL-ARGS-BASE`
- **Args**: `(STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)`

  > BUG 046: seeds *cuda-shared-cell-offset* from %cuda-shared-layout so LOCAL  >    cells are laid out ABOVE the scratch tensors rather than on top of the first one.  >   >    Endeavour 208: emit-kernel-args (below) wraps this; it records the block operands first.


---
### DEFUN `EMIT-KERNEL-ARGS`
- **Args**: `(STREAM DECLARED-SIG ALIASES RECORDS DISPATCH-INFO)`

  > Endeavour 208 phase 4 wrapper: binds *208-mf-roles* (rank-2 inputs in order -> :a, :b) and  >    *208-mf-params*, then the original.


---
### DEFUN `%RECORD-FIELD-ARGS`
- **Args**: `(STREAM MEMBERS VAR-PATH ARG-INDEX RECORDS ALIASES)`

  > Recursively emit field initialization for record args.  >    Returns (values new-arg-index list-of-arg-names).


---
### DEFUN `%TENSOR-LENGTH-CPP-VAR`
- **Args**: `(SYM)`

  > Convert a tensor parameter symbol to its C++ length variable.  >    The CUDA hoist emits 'uint64_t <name>_length = N;' for each tensor param,  >    which we reference at dispatch time.


---
### DEFUN `%NORMALIZE-DERIVE-FROM`
- **Args**: `(RAW)`

  > Normalize :derive-from value into a list:  >      <symbol>           -> (<symbol>)  ;; tensor case  >      (sym1 sym2 ...)    -> (sym1 sym2 ...)  >      nil                -> nil


---
### DEFUN `%DERIVE-FROM-IS-TENSOR-P`
- **Args**: `(RAW)`

  > Returns T if :derive-from was supplied as a bare symbol (tensor name).


---
### DEFUN `%CUDA-TENSOR-EXTENT-CPP-VAR`
- **Args**: `(SYM K)`

  > C++ per-dimension extent variable for a tensor parameter: <name>_ext<k>.  >    The flat <name>_length that %tensor-length-cpp-var yields carries no shape and so cannot  >    size a rank-N grid — dividing it by a tile width is what the old :exact tensor branch did.


---
### DEFUN `%CUDA-EMIT-TILE-GRID`
- **Args**: `(STREAM DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE CAN-STRIDE)`

  > Emit gridX/gridY/gridZ covering the output tile grid: ceil(extent[k] / tile[k]) per axis,  >    axis k drawn from dimension k of the :derive-from source, then guard against the device's  >    maxGridDim.  CAN-STRIDE (i.e. :strided) decides clamp-vs-error; see the header comment.


---
### DEFUN `%CUDA-EMIT-STRIDED-GRID`
- **Args**: `(STREAM BLOCK-X BLOCK-Y OCCUPANCY DERIVE-FROM
              DERIVE-FROM-IS-TENSOR SHARED-BYTES COMPUTE-UNITS &OPTIONAL
              (BLOCK-Z 1))`

  > :strategy :strided -- a grid of max occupancy (cuOccupancyMaxActiveBlocksPerMultiprocessor x SMs),  >    optionally derated by :occupancy.  COMPUTE-UNITS, from the hardware profile, replaces the device  >    SM query when set.  BLOCK-Z (227, BUG 173) counts in the block size.


---
### DEFUN `%CUDA-EMIT-FIXED-GRID`
- **Args**: `(STREAM SET-TO BLOCK-X)`

  > :set-to INTEGER -- a fixed 1-D grid of SET-TO threads, in blocks of BLOCK-X.


---
### DEFUN `%CUDA-EMIT-EXACT-GRID`
- **Args**: `(STREAM DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE BLOCK-X
              BLOCK-Y &OPTIONAL (BLOCK-Z 1))`

  > :strategy :exact with :derive-from -- ceil(extent / tile) per axis: from a tensor's length, or from up  >    to three scalar parameters.  The tile is :tile-shape when declared, else the block.  >    227 (BUG 173): the third axis used to be dropped (gridZ = 1).


---
### DEFUN `%CUDA-EMIT-ONE-THREAD-PER-GRID`
- **Args**: `(STREAM DERIVE-FROM BLOCK-X)`

  > :strategy :one-thread-per (or the unstated default) with :derive-from TENSOR -- one thread per element  >    of the tensor, in blocks of BLOCK-X.


---
### DEFUN `%CUDA-EMIT-DIMS-GRID`
- **Args**: `(STREAM SET-TO DERIVE-FROM BLOCK-X BLOCK-Y &OPTIONAL (BLOCK-Z 1))`

  > :set-to LIST, or :derive-from a list of SCALAR parameters -- a 1-3-D grid, each axis ceil(dim / block)  >    where a dim is an integer or a parameter.  227 (BUG 173): the z axis used to be dropped (gridZ = 1).


---
### DEFUN `%CUDA-EMIT-LAUNCH-LAMBDA`
- **Args**: `(STREAM BLOCK-X BLOCK-Y SHARED-BYTES &OPTIONAL (BLOCK-Z 1))`

  > The launch itself: an `_crisp_launch` lambda over the final gridX/gridY/gridZ, called once for the  >    correctness readback that follows.  emit-launch anchors its cluster-grid fix-up on this lambda's  >    first line, so it must stay the first thing after ALL grid computation.  (The lambda also served  >    the --mma-bench timed relaunch loop, retired 2026-10-16.)  >   >    BUG 135: a failed launch is fatal.  The lambda returns the result and CUDA_CHECK ends the program.  >    It used to print to stderr and carry on, so the harness reported success and compared buffers  >    nothing had written.  cuCtxSynchronize does not report a launch that never happened.


---
### DEFUN `%EMIT-LAUNCH-BASE`
- **Args**: `(STREAM DISPATCH-INFO SHARED-BYTES &OPTIONAL COMPUTE-UNITS)`

  > Emit cuLaunchKernel call with grid/block dims from dispatch-info.  >    Supports:  >      :strategy :strided        — max occupancy (cuOccupancyMaxActiveBlocksPerMultiprocessor)  >      :strategy :one-thread-per — grid sized to derive-from source  >      :strategy :exact          — grid sized via derive-from / local-size (or tile-shape if present)  >      :set-to integer/list      — fixed grid  >    And :derive-from can be a single tensor symbol (uses <name>_length) or a list  >    of scalar parameter names (uses <name>_arg).  >    COMPUTE-UNITS, when non-NIL, is the active hardware profile's :compute-units;  >    the :strided strategy then uses that fixed SM count instead of querying the  >    device (CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT), so a shrunken profile takes  >    effect host-side.  >    Endeavor 140 (dynamic-SMEM opt-in): a kernel needing >48KB SMEM (n128-pipe, n256, wgmma  >    big-tile, ...) must cuFuncSetAttribute MAX_DYNAMIC_SHARED_SIZE_BYTES or the launch silently  >    fails (CUDA_ERROR_INVALID_VALUE).  >    Each strategy's grid is emitted by its own %CUDA-EMIT-*-GRID (refactor-oct, 2026-10-16).


---
### DEFUN `EMIT-LAUNCH`
- **Args**: `(STREAM DISPATCH-INFO SHARED-BYTES &OPTIONAL COMPUTE-UNITS
              KERNEL-NAME)`

  > Endeavor 152: renders %emit-launch-base to a string and injects the  >    cluster grid reconciliation immediately BEFORE the launch lambda -- i.e. after every strategy  >    has finished computing gridX/gridY/gridZ and after the device-limit clamping, so the  >    reconciliation is the last word on the grid.  >   >    Endeavour 181: the :match-num-workgroups scratch blocks (*cuda-deferred-scratch*) are injected at the  >    same anchor, AFTER the fix-up, so they size from the grid that is actually launched.


---
### DEFUN `%CUDA-MMA-INT-OFFSET`
- **Args**: `(ROLE ELEM-STR)`

  > Added to an integer operand's fill, so the values can expose a wrong sign.  CHAR straddles zero and  >    UCHAR sits above 127.  The same values as the L0 harness's %l0-mma-int-offset.


---
### DEFUN `%CUDA-EMIT-MMA-REFERENCE-BASE`
- **Args**: `(STREAM ALLOCATIONS)`

  > Emit a stride-agnostic host reference C = A.B (copy A/B/C back to host, compare).  >   >    Endeavour 165: the reference follows the kernel's ELEMENT TYPE instead of being emitted in  >    float throughout.  Against an fp64 kernel the old form read 8-byte buffers as 4-byte floats,  >    so MMA_WRONG would have been a statement about the HARNESS, not the kernel -- and would have  >    burned a GPU rental to say nothing.  >   >    :elem-type is already on every allocation as a C++ type string; emit-readback beside this  >    function has always used it.  Only this reference hardcoded float.  >   >    THE TOLERANCE FOLLOWS THE TYPE, which is the whole point at 64 bits.  tf32 keeps 1e-2 relative  >    because tf32 carries ~10 mantissa bits.  fp64 gets 1e-10 -- tight enough that a path which  >    silently computed in single precision FAILS, the same discriminating property the endeavour's  >    benchmark oracle has.  Run at tf32's tolerance an fp64 check would pass on an fp32 result and  >    tell us nothing.  >   >    Float emission is byte-identical to before.  >   >    Endeavour 208: %cuda-emit-mma-reference (below) wraps this; a block-scaled kernel gets its own reference.


---
### DEFUN `%CUDA-EMIT-MMA-REFERENCE`
- **Args**: `(STREAM ALLOCATIONS)`

  > Endeavour 208 phase 4 wrapper: with block-matrix operands, the reference is  >      C[i][j] = sum_k (dec(A[i][k]) * sA(i, k/vec)) * (dec(B[k][j]) * sB(j, k/vec))  >    with the scales read through the :blocked-128x4 layout, compared in float with a tolerance of 1e-3  >    of the sum of |terms| (the products are exact; only the summation order may differ).  Anything  >    else goes to the original.


---
### DEFUN `%CUDA-PRINT-PREFIX`
- **Args**: `(ELEM-TYPE)`

  > Unary + for an 8-bit element, so C++ prints a number rather than a raw byte.  Empty otherwise.


---
### DEFUN `EMIT-READBACK`
- **Args**: `(STREAM ALLOCATIONS)`

  > Emit cuMemcpyDtoH and print buffer contents.  Endeavor 134: appends host-reference C=A·B.  >    Endeavour 193: first the log (if the module logs) and the die report (if it can die) -- the kernel  >    has synchronised.


---
### DEFUN `%193-CUDA-EMIT-DIE-REPORT`
- **Args**: `(STREAM)`

  > Endeavour 193.  C++ that reads the die record and prints the DIE line from the site table.


---
### DEFUN `%193-CUDA-EMIT-LOG-REPORT`
- **Args**: `(STREAM)`

  > Endeavour 193.  C++ that reads __crisp_log by name (cuModuleGetGlobal) and prints it.


---
### DEFUN `%208-MMA-16BIT-KIND`
- **Args**: `(ELEM-TYPE)`

  > Endeavour 208.  :bf16 / :f16 for a bfloat16 / half Crisp element type, else NIL.


---
### DEFUN `%208-EMIT-16BIT-FILL`
- **Args**: `(STREAM TOTAL-ELEMS KIND MODULUS)`

  > Endeavour 208.  Fill a 16-bit MMA operand with (_i % MODULUS) ENCODED as KIND.  Small integers are  >    exact in both formats, so the reference is exact too.


---
### DEFUN `%208-EMIT-16BIT-DECODER`
- **Args**: `(STREAM KIND)`

  > Endeavour 208.  The reference's decoder for a 16-bit operand of KIND.


---
### DEFUN `%208-EMIT-16BIT-DECODER-NAMED`
- **Args**: `(STREAM KIND NAME)`

  > Endeavour 208.  A decoder lambda NAME for a 16-bit value of KIND (:bf16 / :f16).


---
### DEFUN `%208-MF-EPB`
- **Args**: `(MF)`

  > Endeavour 208.  Codes per byte of the block described by the :microfloat plist MF.


---
### DEFUN `%208-EMIT-ARGS-TAIL`
- **Args**: `(STREAM NM PTR BYTES RANK STRIDES EXTENTS LENGTH)`

  > Endeavour 208.  The tensor ABI after the allocation, as %cuda-emit-tensor-arg emits it: ptr,  >    byte_size, offsets, strides, extents, length.  Returns the arg names in order.


---
### DEFUN `%208-EMIT-MF-CODES-ARG`
- **Args**: `(STREAM PARAM-NAME MF ARG-INDEX)`

  > Endeavour 208 phase 4.  A block matrix (role :a = (M K), :b = (K N) K-contiguous): allocated and  >    filled as bytes -- fp4 two distinct codes per byte, every code reachable; fp8 finite codes with both  >    signs -- with element extents and strides for the kernel and byte-space <nm>_bext<k> / <nm>_bstr<k>  >    for its TMA descriptor.


---
### DEFUN `%208-EMIT-MF-SCALES-ARG`
- **Args**: `(STREAM PARAM-NAME MF ARG-INDEX)`

  > Endeavour 208 phase 4.  The scales of block matrix (:scales-of) in :blocked-128x4: rows R (M for A,  >    N for B) padded to 128, K/vec scales per row padded to 4; R/128 x K/(4 vec) atoms of 512 bytes.  >    Filled with finite positive scales near 1 (ue8m0 2^-2..2^2, ue4m3 0.5..1.9).


---
### DEFUN `%208-REPLACE-ALL`
- **Args**: `(STRING OLD NEW)`

  > Endeavour 208.  STRING with every occurrence of OLD replaced by NEW.


---
### DEFUN `%208-EMIT-MF-DECODERS`
- **Args**: `(STREAM)`

  > Endeavour 208 phase 4.  C decoders of the OCP microfloat formats, exact (powers of two).


---
### DEFUN `%208-MF-ELEM-EXPR`
- **Args**: `(ALLOC ROW COL)`

  > Endeavour 208 phase 4.  C expression decoding element (ROW COL) of the block matrix ALLOC (role :a  >    is (M K), :b is (K N)); fp4's even element is the low nibble (D-206-3).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hoist-cuda\package.lisp`

## File: `C:\Users\cperk\Documents\crisp-man\src\hoist-l0\main.lisp`

### DEFVAR `*L0-SELECTED-REGISTERS-PER-THREAD*`

  > Endeavor 144 Phase 4: the per-thread register allocation the COMPILER selected for this  >    module, read from the metacrisp's (:hardware-profile ... :selected-registers-per-thread N).  >    NIL when no profile was active or no kernel needed more than the default allocation.  >    Consumed by generate-module-loading to set ze_module_desc_t.pBuildFlags.


---
### DEFVAR `*L0-REGISTER-MODES*`

  > Endeavor 144 Phase 4: the profile's selectable :max-registers-per-thread modes (a list),  >    so the hoist can tell whether the selected allocation IS the default (emit nothing) or a  >    larger mode (emit the IGC flag).


---
### DEFVAR `*L0-COMPUTE-UNITS*`

  > Endeavor 144 Phase 6: the active profile's :compute-units (Xe-cores on Intel), or NIL.  >    Latched by %l0-latch-hardware-profile; consumed by %l0-emit-occupancy-and-strategy to  >    replace the queried numSlices*numSubslicesPerSlice product.


---
### DEFVAR `*L0-SIMD-WIDTH*`

  > Endeavour 175: the active hardware profile's :simd-width (lanes per warp), or NIL.  >    Latched by %l0-latch-hardware-profile; consumed by the symbolic scratch-size resolver.


---
### DEFUN `%L0-HK-EMIT-WRAPPERS`
- **Args**: `(STREAM)`

  > File-scope C++: every argument and the group size go through these, so the launch-object check  >    can compare what this launcher actually passed with what the API computes.


---
### DEFUN `%L0-HK-LAUNCH-CHECK-BLOCK`

  > main()-scope C++ inserted just before the launch: a compile-API launch object fed with the values  >    this launcher actually passed (read back from the recorded arguments, exactly what an API caller  >    would supply), then its local size, group counts and scratch byte sizes CHECKED against this  >    launcher's own -- any mismatch fails the run -- and the launch then uses the API's group counts.


---
### DEFUN `%L0-HK-REWRITE`
- **Args**: `(TEXT)`

  > The source-mode rewrite of a generated L0 launcher's TEXT:  >      `zeKernelSetArgumentValue(kernel, <digits>,` -> `crisp_set_arg(kernel, (uint32_t)crisp_slot[<digits>],`  >        (every slot from the API's answers, and recorded for the launch check);  >      `zeKernelSetGroupSize(kernel,` -> `crisp_set_group_size(kernel,` (recorded);  >      and %l0-hk-launch-check-block inserted just before the launch call.  >    BUG 133: the highest argument index must match the metacrisp's slot count (%hk-check-argument-count).


---
### DEFUN `%L0-LATCH-HARDWARE-PROFILE`
- **Args**: `(DATA)`

  > Endeavor 144: cache the active hardware profile's L0-relevant decisions in the specials  >    above, from an already-parsed metacrisp plist.  >   >    This lives HERE rather than in parse-metacrisp-file (src/hoist/common.lisp) on purpose.  >    `common` is shared by BOTH hoist backends, and crisp-hoist-cuda depends only on  >    crisp-hoist-common — it never loads this package.  An earlier version latched from  >    common.lisp via (find-symbol ... :crisp.hoist.l0), which is a PACKAGE-ERROR in the CUDA  >    binary and broke every TEST-HOIST spec on both backends.  Backend-specific state belongs in  >    the backend; the dependency only ever points hoist-l0 -> hoist-common.


---
### DEFUN `%MMA-PARSE-ARGS`
- **Args**: `(ARGS)`

  > Return (values metacrisp-path (M N K)-or-NIL scale), extracting --mma-test=M,N,K and an optional  >    --mma-scale=S flag.  --mma-bench was RETIRED on 2026-10-16: matmul benchmarks are measured by the  >    reviewed fixtures in benchmarks/matmul/crisp/, never by a per-kernel generated harness, so the flag  >    is refused by name rather than mistaken for the metacrisp path.


---
### DEFUN `MAIN`

  > Entry point for crisp-hoist-l0.exe.  Endeavor 134: accepts --mma-test=M,N,K.


---
### DEFUN `GENERATE-L0-LAUNCHER`
- **Args**: `(METACRISP-PATH)`

  > Generate Level Zero C++ launcher code from metacrisp file.  >    Extended to extract and pass dispatch declarations to generate-cpp-main.


---
### DEFUN `GENERATE-CPP-PREAMBLE`
- **Args**: `(STREAM METACRISP-PATH KERNEL-NAME OUTPUT-NAME)`

  > Generate C++ file preamble comment


---
### DEFUN `GENERATE-CPP-INCLUDES`
- **Args**: `(STREAM)`

  > Generate C++ includes


---
### DEFUN `GENERATE-CPP-STRUCTS`
- **Args**: `(STREAM STRUCTS)`

  > Generate C++ struct definitions from metadata.  >    For (array T N) member types: emits 'T name[N]' for the field declaration  >    and a loop in operator<< to print all elements space-separated.  >    operator<< prints values space-separated (no field names, no braces)  >    so HOIST-EXPECT substring checks work correctly.


---
### DEFUN `GENERATE-CPP-TYPEDEFS`
- **Args**: `(STREAM ALIASES)`

  > Generate C++ typedef declarations from type aliases


---
### DEFUN `GENERATE-CPP-HELPERS`
- **Args**: `(STREAM)`

  > Generate C++ helper functions.  The 16-bit float helpers (Endeavour 155) are no longer here:  >    since 225 (BUG 192) %hoist-emit-16bit-helpers emits them BEFORE the struct definitions, which  >    use them.


---
### DEFUN `%L0-MMA-INT-ELEM-P`
- **Args**: `(ELEM)`

  > T for an integer MMA element type.  Metadata has already reduced a derived type to its primitive.


---
### DEFUN `%L0-MMA-INT-OFFSET`
- **Args**: `(ROLE ELEM)`

  > Added to an integer operand's fill, so the values can expose a wrong sign bit.  CHAR straddles zero,  >    so reading it unsigned gives a wrong product.  UCHAR sits above 127, so reading it signed does too.  >    Used by BOTH the fill and the reference, like %l0-mma-fill-modulus.


---
### DEFUN `%L0-MMA-INT-REFERENCE-P`
- **Args**: `(ALLOCATIONS)`

  > T when C's element is an integer, so the host reference must be exact integer math.


---
### DEFUN `%L0-EMIT-MMA-INT-REFERENCE`
- **Args**: `(STREAM ALLOCATIONS)`

  > The integer form of %l0-emit-mma-reference: same strided sample, exact comparison, and operands  >    recomputed from the fill formula through their own C++ type, so the sign of the reference is the  >    sign the host wrote.


---
### DEFUN `%L0-EMIT-MMA-REFERENCE`
- **Args**: `(STREAM ALLOCATIONS)`

  > Emit a stride-agnostic host reference C = A·B, checked on a STRIDED 64x64 sample of C.  >   >    2026-09-12: this used to check only the TOP-LEFT 64x64 corner of C.  That is the same cost as  >    a strided sample and blind to every tile it does not reach -- a kernel that wrote only its  >    first tile printed MMA_CORRECT.  It mattered more than it looked: on BMG six of the twelve  >    section-1 ladder kernels (chap1..chap3, tf32 and bf16) are measured through THIS harness,  >    because the reviewed fixture cannot bind SLM tensor arguments.  The strided form mirrors  >    benchmarks/matmul/crisp/bench_harness_l0.cpp, which made the same change for the same reason.  >   >    Cost is unchanged in kind: ~64x64 samples x K, well under a second at N=16384.  C is read back  >    over its whole extent, so the sample can land anywhere; the operands are still RECOMPUTED from  >    the fill formula rather than read (see endeavour 155: a host dereference of USM aborts on the  >    BMG/WSL driver).  The final line is still exactly MMA_CORRECT / MMA_WRONG, which is what  >    HOIST-EXPECT and matmul.py match; the sample count is printed on the line before it.


---
### DEFUN `%L0-F16-ENCODER`
- **Args**: `(ELEM-TYPE)`

  > C++ function name that converts a float TO ELEM-TYPE's 16-bit encoding, or NIL when ELEM-TYPE  >    is not a 16-bit float (in which case a plain cast is correct and is what the caller emits).


---
### DEFUN `%L0-PRINT-PREFIX`
- **Args**: `(ELEM-TYPE)`

  > Unary + for an 8-bit element, so C++ prints a number rather than a raw byte.  Empty otherwise,  >    because + does not apply to a struct.  A plain 16-bit buffer prints its uint16_t BITS on  >    purpose (186/01-02 check round-to-nearest-even bit-exactly); a soa-vector's 16-bit member  >    prints decoded instead (225, BUG 192: see the %soa-emit-print call).


---
### DEFUN `GENERATE-CPP-MAIN`
- **Args**: `(STREAM KERNEL-NAME SPV-PATH DECLARED-SIG ALIASES RECORDS
              &OPTIONAL DISPATCH-INFO)`

  > Generate C++ main.  Endeavor 134: under --mma-test, appends a host-reference C=A·B check.  >    Endeavor 150: buffer-print cap raised 100 -> 512 so MMA-sized output tiles are printable  >    and can be checked with a HOIST-EXPECT: BUFFER expectation.  >   >    Endeavour 166: the buffer print reads the HOST MIRROR, and copies the device buffer into  >    it first.  Printing `X_ptr[i]` would now be a host dereference of device memory -- which  >    on Level Zero is not a compile error and not necessarily a crash, so getting this wrong  >    would have shown up as wrong NUMBERS in HOIST-EXPECT rather than as a failure that names  >    itself.


---
### DEFUN `GENERATE-L0-INIT`
- **Args**: `(STREAM)`

  > Generate Level Zero initialization code


---
### DEFUN `%L0-REGISTER-BUILD-FLAGS`

  > Endeavor 144 Phase 4: the IGC build-flag string for the compiler-selected register  >    allocation, or NIL when nothing needs to be requested.  >   >    Emits `-ze-opt-large-register-file` only when the selected allocation is ABOVE the  >    profile's default (first) mode.  Returning NIL for the default case matters: large-GRF  >    is not free — it halves threads-per-EU — so it must be requested only for kernels whose  >    register demand actually exceeds the default allocation.


---
### DEFUN `GENERATE-MODULE-LOADING`
- **Args**: `(STREAM SPV-PATH)`

  > Generate SPIR-V module loading code.  >   >    Endeavor 144 Phase 4: pBuildFlags now carries the compiler-selected register allocation  >    (see %l0-register-build-flags) instead of being unconditionally nullptr.  >    Endeavour 190: under --hoist-kernel=source the SPIR-V comes from the compile API at run time.


---
### DEFUN `%L0-EMIT-SPIRV-FILE-READ`
- **Args**: `(STREAM SPV-PATH)`

  > The launcher's spirv_data, read from SPV-PATH (the ordinary --hoist-kernel=file launcher).


---
### DEFUN `%L0-EMIT-MODULE-CREATE`
- **Args**: `(STREAM)`

  > zeModuleCreate over the launcher's spirv_data (however it was obtained), with the  >    compiler-selected register build flags (Endeavor 144 Phase 4).


---
### DEFUN `%L0-TENSOR-LENGTH-CPP-VAR`
- **Args**: `(SYM)`

  > Convert a tensor parameter symbol to its C++ length variable.  >    The L0 hoist emits 'uint64_t <name>_length = N;' for each tensor param.


---
### DEFUN `%L0-NORMALIZE-DERIVE-FROM`
- **Args**: `(RAW)`

  > Normalize :derive-from value into a list:  >      <symbol>           -> (<symbol>)  ;; tensor case  >      (sym1 sym2 ...)    -> (sym1 sym2 ...)  >      nil                -> nil


---
### DEFUN `%L0-DERIVE-FROM-IS-TENSOR-P`
- **Args**: `(RAW)`

  > Returns T if :derive-from was supplied as a bare symbol (tensor name).


---
### DEFUN `%L0-DIM-TO-GC`
- **Args**: `(DIM LOCAL-VAL)`

  > Convert a dimension value (integer or symbol) to C++ expression for group count.


---
### DEFUN `%L0-EMIT-OCCUPANCY-AND-STRATEGY`
- **Args**: `(STREAM IS-STRIDED IS-INTERLEAVED OCCUPANCY DERIVE-FROM-IS-TENSOR
              DERIVE-FROM)`

  > Emit strategy descriptions and max-occupancy calculation.  >   >    Endeavor 144 Phase 6: when a hardware profile supplies :compute-units, it REPLACES the  >    queried numSlices*numSubslicesPerSlice (Xe-core count) in the occupancy formula; the  >    per-Xe-core terms stay queried.  See the decision block above.


---
### DEFUN `%L0-TENSOR-EXTENT-CPP-VAR`
- **Args**: `(SYM K)`

  > Convert a tensor parameter symbol to its C++ extent variable for dimension K.  >    The L0 hoist emits 'uint64_t <name>_ext<k> = N;' for each tensor param dimension  >    (see generate-kernel-arguments-with-usm).  Companion to %l0-tensor-length-cpp-var,  >    which yields the flat length and is therefore useless for rank-N grid geometry.


---
### DEFUN `%L0-EMIT-TILE-GRID-LIMIT-GUARD`
- **Args**: `(STREAM CAN-STRIDE DECLARED-AXES)`

  > Emit the ze_device_compute_properties_t guard for a tile-grid dispatch.  >   >    DECLARED-AXES is the subset of (var limit label) triples whose group-count variable was  >    actually emitted — a rank-2 kernel declares only _gx/_gy, so guarding _gz would not compile.  >   >    CAN-STRIDE distinguishes the two cases, and the distinction is a CORRECTNESS one:  >   >      :strided — the kernel's tile-stride loop covers any tile the grid does not reach, so  >                 clamping the grid to the device limit is SAFE.  It costs throughput, not  >                 correctness.  We clamp and warn.  >      :exact   — one workgroup per tile, no loop.  A clamped grid would SILENTLY SKIP TILES,  >                 so exceeding the limit must be a hard error, not a clamp.  >   >    Measured on BMG (Arc B580) 2026-07-26: maxGroupCountX/Y/Z all report UINT32_MAX, so a  >    32x32-tile cover would not reach the limit until N ~ 1.4e11.  This guard is therefore  >    inert on that part — it is here because exact-cover dispatch made the grid scale with the  >    PROBLEM rather than with the hardware, so the bound is now reachable in principle where  >    it previously was not, and because the strided/exact split above must not be silent.


---
### DEFUN `%L0-EMIT-TILE-GRID-GROUP-COUNT`
- **Args**: `(STREAM DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE &OPTIONAL
              CAN-STRIDE)`

  > Emit a rank-N ze_group_count_t covering the OUTPUT TILE GRID: one workgroup per tile,  >    ceil(extent_k / tile_k) along each axis, with dispatch axis k drawn from dimension k  >    of the :derive-from source.  >   >    DERIVE-FROM-IS-TENSOR selects the source of each extent: a tensor contributes  >    <name>_ext<k> (per-dimension), a scalar list contributes its k'th parameter.  Note the  >    tensor case must NOT use <name>_length — the flat element count carries no shape, and  >    dividing it by tile-x is what the old :exact tensor branch did.  >   >    Rank comes from the length of TILE-SHAPE, clamped to the 3 axes L0 dispatches.  Axes  >    beyond that rank are the literal 1 in the initializer rather than a declared variable,  >    so a rank-2 kernel emits `{ _gx, _gy, 1 }` and carries no unused _gz.


---
### DEFUN `%L0-EMIT-GROUP-COUNT`
- **Args**: `(STREAM IS-STRIDED IS-INTERLEAVED IS-EXACT IS-ONE-THREAD-PER
              DISPATCH-DECL SET-TO DERIVE-FROM DERIVE-FROM-IS-TENSOR TILE-SHAPE
              LOCAL-X LOCAL-Y &OPTIONAL (LOCAL-Z 1))`

  > Emit group count logic for ze_group_count_t groupCount.  >   >    Endeavour 227 (BUG 173): LOCAL-Z is the workgroup's z extent.  Every z group count divides by it,  >    as x and y divide by theirs; it used to pass the global z through as the group count.  >   >    Endeavor 143: when :tile-shape is present on a :strided or :exact kernel, the grid is  >    the rank-N tile grid (see %l0-emit-tile-grid-group-count) regardless of strategy —  >    :tile-shape now determines grid SHAPE, :strategy only sizing policy along it.  The  >    bare :strided path (no tile-shape, e.g. 1-D vector grid-stride) keeps occupancy sizing  >    but corrects the hardware-thread/work-item units error described in the overlay notes.


---
### DEFUN `%L0-EMIT-DISPATCH`
- **Args**: `(STREAM GLOBAL-DECL LOCAL-DECL NUM-GROUPS-DECL)`

  > Emit zeKernelSetGroupSize and ze_group_count_t based on dispatch declarations.  >    Supports:  >      :strategy :strided        — max occupancy (zeDeviceGetProperties +  >                                  optional zeKernelGetProperties)  >      :strategy :one-thread-per — grid sized to derive-from source  >      :strategy :exact          — grid sized via derive-from / local-size (or tile-shape if present)  >      :strategy :interleaved    — not yet implemented (default dispatch)  >    :set-to scalar/list       — fixed grid  >    :derive-from can be a single tensor symbol (uses <name>_length) or a list  >    of scalar parameter names (uses <name>_arg).  >   >    Endeavor 143: a :tile-shape on a :strided/:exact kernel makes the grid the rank-N tile grid,  >    so the occupancy preamble is suppressed in that case — it would be dead code.


---
### DEFUN `GENERATE-KERNEL-LAUNCH`
- **Args**: `(STREAM KERNEL-NAME DECLARED-SIG ALIASES RECORDS &OPTIONAL
              DISPATCH-INFO)`

  > Generate kernel creation and launch code. Returns list of USM allocations.  >    Extended to accept dispatch-info plist with :global-size, :local-size, :num-groups.  >    (Its --mma-bench timing block, Endeavours 142/143, was retired 2026-10-16 -- benchmarks use the  >    reviewed fixture, benchmarks/matmul/crisp/bench_harness_l0.cpp.)


---
### DEFUN `%193-L0-EMIT-DIE-REPORT`
- **Args**: `(STREAM)`

  > Endeavour 193.  C++ that reads the die record and prints the DIE line from the site table.


---
### DEFUN `%193-L0-EMIT-LOG-REPORT`
- **Args**: `(STREAM)`

  > Endeavour 193.  C++ that reads @__crisp_log by name (zeModuleGetGlobalPointer) and prints it.


---
### DEFUN `%RECORD-FIELD-ARGS`
- **Args**: `(STREAM MEMBERS VAR-PATH ARG-INDEX RECORDS ALIASES)`

  > Recursively emit field initialization and zeKernelSetArgumentValue calls  >    for all leaf fields of a record, following nested records.  >    Array-typed members are SROA'd: iota-initialized and passed as N  >    individual scalar args (one per element), matching the compiler's  >    physical signature which explodes (array T N) to N scalar slots.  >    Returns the updated arg-index after consuming all fields.


---
### DEFVAR `*L0-STAGING*`

  > Accumulates (:dev PTR-VAR :host HOST-VAR :bytes EXPR) for every device buffer emitted  >    while generating one kernel's arguments.  GENERATE-KERNEL-ARGUMENTS-WITH-USM binds it and  >    drains it into a single host-to-device staging block.  >   >    It is a special rather than a return value because the three emitters that allocate  >    (%L0-EMIT-CELL-ARG, %L0-EMIT-TENSOR-ARG, %L0-EMIT-GLOBAL-SCRATCH-TENSOR-ARG) have three  >    different return conventions -- one returns an index, two return an index and a plist --  >    and threading a fourth value through all of them would have been a larger change than the  >    feature.


---
### DEFUN `%L0-EMIT-STAGED-ALLOC`
- **Args**: `(STREAM CONTEXT-VAR DEVICE-VAR TYPE-STR PTR-VAR HOST-VAR
              COUNT-EXPR PARAM-NAME)`

  > Emit a DEVICE allocation and its pinned-host staging mirror for one kernel parameter.  >   >    COUNT-EXPR is a C++ expression for the ELEMENT count (a literal or a variable); the byte  >    size is formed as `COUNT-EXPR * sizeof(TYPE-STR)` and recorded, so the copy and the  >    allocation can never disagree about the size.  >   >    The mirror is zeMemAllocHost rather than malloc for the same reason the benchmark probe  >    used pinned memory: an unpinned source makes the driver stage the copy through a bounce  >    buffer of its own, which is a second variable nobody asked for.


---
### DEFUN `%L0-EMIT-H2D-STAGING`
- **Args**: `(STREAM CONTEXT-VAR DEVICE-VAR)`

  > Emit one host-to-device copy for every buffer recorded in *L0-STAGING*.  >   >    Deliberately its OWN command list and queue rather than an append to `cmdList`.  cmdList  >    was re-executed by the --mma-bench loop (retired 2026-10-16), so staging appended there would  >    have been re-run and TIMED on every benchmark iteration.  Keeping staging separate costs one  >    extra queue at startup and keeps the kernel's command list a pure launch.


---
### DEFUN `%L0-EMIT-D2H-READBACK`
- **Args**: `(STREAM ALLOC)`

  > Emit a device-to-host copy of one allocation into its staging mirror.  >   >    Only needed where the host actually reads the buffer, which is the buffer print, so this  >    is emitted INSIDE the print's `size <= 512` guard -- a launcher for a large tensor should  >    not drag the whole thing back across the bus to not print it.


---
### DEFUN `%L0-EMIT-CELL-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR IS-LOCAL ALIASES
              CONTEXT-VAR DEVICE-VAR ARG-INDEX)`

  > Emit the 3 kernel arguments for a cell parameter (ptr, byte-size, offset).  >   >    Endeavour 166: the GLOBAL branch now allocates device memory plus a host staging mirror.  >    The initialisation -- iota for an array cell, zero for a scalar cell -- writes the MIRROR;  >    %L0-EMIT-H2D-STAGING copies it to the device before the launch.  The LOCAL branch is  >    untouched: local memory is never host-visible in the first place.


---
### DEFPARAMETER `*L0-SCRATCH-WARP-SIZE-FALLBACK*`

  > Lanes per warp assumed when no hardware profile is active.  Matches the compiler's own  >    fallback in %173-warp-size, and MUST stay equal to it: the kernel computes its warp count  >    from one and the host sizes the buffer from the other, so a disagreement is a wrong answer  >    rather than a failure.


---
### DEFUN `%L0-SCRATCH-WARP-SIZE`

  > Lanes per warp for scratch sizing: the active profile's :simd-width, else the fallback.


---
### DEFUN `%L0-SCRATCH-SYMBOLIC-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > T when SIZE-EXPR is a symbolic (keyword) scratch size rather than a concrete extent.


---
### DEFUN `%L0-SCRATCH-SYMBOLIC-EXPR`
- **Args**: `(SIZE-EXPR PARAM-NAME)`

  > The C++ expression (a string) giving the ELEMENT COUNT for a symbolic rank-1 scratch size,  >    in terms of the geometry constants %l0-emit-geometry-constants emits.  >   >    Returns a second value: a short human phrase for the generated comment.


---
### DEFUN `%L0-SCRATCH-DIMS`
- **Args**: `(SIZE-EXPR RANK PARAM-NAME)`

  > Per-dimension extents for a scratch tensor.  :size-expr may be a scalar (a SQUARE  >    tensor: all RANK dims equal it), a LIST of RANK integers (a non-square tensor,  >    e.g. make-scratch-matrix float (8 16)), or -- at rank 1 only -- a SYMBOLIC keyword size.  >   >    175: SCOPED TO RANK 1 for the symbolic case deliberately.  A symbolic size names ONE length,  >    and the scalar rule below makes a SQUARE tensor of that size in every dimension -- which for a  >    rank-3 scratch at :match-workgroup-size would be wg^3 elements of SLM (64^3 = 262144 for a  >    64-thread group).  That is not a meaning anyone wants, so rank > 1 keeps the old behaviour (an  >    error) with a message that now says why.


---
### DEFUN `%ELEM-TYPE-BYTES`
- **Args**: `(ELEM-STR)`

  > Byte size of one element whose C++ type is ELEM-STR.  >    Endeavour 224: a host struct (a vector / tensor of structs) is sized from its members.


---
### DEFUN `%L0-EMIT-SYMBOLIC-LOCAL-SCRATCH-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE ARG-INDEX SIZE-EXPR)`

  > Emit the 6 kernel arguments (3*rank+3 at rank 1) for a workgroup-local scratch VECTOR whose  >    length is a symbolic size, phrasing every one as a C++ expression over the geometry constants.  >    Mirrors %l0-emit-concrete-local-scratch-tensor-arg's argument ORDER exactly:  >    ptr, byte-size, offset[0], stride[0], extent[0], length.


---
### DEFUN `%L0-EMIT-LOCAL-SCRATCH-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

  > A rank-1 SYMBOLIC size takes the expression emitter; every other scratch tensor goes to the  >    concrete 3N+3 walk below.  Split this way rather than branching inside that walk so it stays  >    the single source of truth for the concrete case.


---
### DEFUN `%L0-EMIT-CONCRETE-LOCAL-SCRATCH-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

---
### DEFVAR `*L0-DEFERRED-SCRATCH*`

  > Endeavour 181.  C++ blocks (strings, newest first) for global scratch whose size is the group count,  >    held back by the argument walk and written out by %l0-emit-deferred-scratch once %l0-emit-dispatch  >    has declared `groupCount`.


---
### DEFUN `%L0-GLOBAL-SIZE-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > Endeavour 201.  T when SIZE-EXPR is the symbolic :match-global-size (one element per thread in the  >    grid -- a look-back-scan's status words).


---
### DEFUN `%L0-NUM-WORKGROUPS-SIZE-P`
- **Args**: `(SIZE-EXPR)`

  > T when SIZE-EXPR is sized by the group count: the symbolic :match-num-workgroups (181) or  >    :match-global-size (201, the group count times wg_size).  Both are only known once the dispatch has  >    declared `groupCount`, so both are deferred.


---
### DEFUN `%L0-DEFERRED-GLOBAL-SCRATCH-BLOCK`
- **Args**: `(PARAM-NAME PARAM-TYPE CONTEXT-VAR DEVICE-VAR ARG-INDEX SIZE-EXPR)`

  > Endeavour 181.  The C++ block (a string) that allocates a rank-1 GLOBAL scratch vector of one element  >    per workgroup and binds its 6 kernel arguments (ptr, byte-size, offset[0], stride[0], extent[0],  >    length -- %l0-emit-symbolic-global-scratch-arg's order).  It is emitted AFTER the group count, so it  >    reads `groupCount` directly.  Zeroed once, as all global scratch is (endeavour 179's contract), by a  >    memory fill on the main command list with a barrier before the launch that follows -- no staging  >    mirror, because there is nothing to copy.  >   >    Endeavour 201: under :match-global-size (SIZE-EXPR) the count is the group count times wg_size -- one  >    element per thread in the grid.


---
### DEFUN `%L0-EMIT-DEFERRED-SCRATCH`
- **Args**: `(STREAM)`

  > Endeavour 181.  Writes the held-back :match-num-workgroups scratch blocks, oldest first, and clears  >    them.  Called right after %l0-emit-dispatch, which is where `groupCount` is declared.


---
### DEFUN `%L0-EMIT-SYMBOLIC-GLOBAL-SCRATCH-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE CONTEXT-VAR DEVICE-VAR ARG-INDEX
              SIZE-EXPR)`

  > BUG 094.  Emit the 6 kernel arguments (3*rank+3 at rank 1) for a GLOBAL scratch VECTOR whose length  >    is a SYMBOLIC size, phrasing every size as a C++ expression over the geometry constants -- the  >    global counterpart of %l0-emit-symbolic-local-scratch-arg.  Argument ORDER matches  >    %l0-emit-global-scratch-tensor-arg exactly: ptr, byte-size, offset[0], stride[0], extent[0], length.  >   >    Allocation and zero-initialisation go through the same staged path as the literal-size case  >    (%l0-emit-staged-alloc + a zeroed host mirror), with the element count as an expression; the  >    staging copy is emitted later in the same function body, where <name>_elems is still in scope.  >   >    Endeavour 176 needs this for grid-reduce-last-man!'s implicit :global-scratch-vec.


---
### DEFUN `%L0-EMIT-GLOBAL-SCRATCH-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE CONTEXT-VAR DEVICE-VAR
              ARG-INDEX)`

  > Emit the 3N+3 kernel arguments for a GLOBAL scratch tensor (an implicit parameter).  >   >    Endeavour 166: device memory plus a host staging mirror.  The zero-initialisation this  >    path has always done now writes the MIRROR and is staged across, which is the part that  >    fails silently if it is forgotten -- scratch is never printed, so a launcher whose scratch  >    holds allocator garbage produces a wrong answer with nothing on stdout to say so.  That is  >    what tests/spec/166-device-memory/03 exists to catch.


---
### DEFUN `%L0-MMA-FILL-MODULUS`
- **Args**: `(ROLE)`

  > Modulus of the deterministic --mma-test fill for an MMA operand ROLE.  Small, coprime, and  >    exactly representable in every supported element type (fp16, bf16, tf32, f32), so the host  >    reference is exact rather than approximate.  Used by BOTH the fill emitter and the reference:  >    if these ever disagree, the check silently validates the wrong product.


---
### DEFUN `%L0-EMIT-TENSOR-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE PARAM-DIR CONTEXT-VAR
              DEVICE-VAR ARG-INDEX DISPATCH-INFO)`

  > Emit the 3N+3 kernel arguments for a declared tensor parameter.  >   >    Endeavour 166: device memory plus a host staging mirror.  Every fill this function  >    emits -- the deterministic --mma-test fill for A/B, the zero for C, the pad-with zero,  >    the plain iota -- now writes the MIRROR and is staged to the device before the launch.  >    The MMA host reference (%L0-EMIT-MMA-REFERENCE) is unaffected: it already copies C back  >    itself and recomputes A/B rather than reading them, so it works against a device pointer  >    exactly as it did against a shared one.


---
### DEFUN `%L0-EMIT-SOA-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME CONTEXT-VAR DEVICE-VAR ARG-INDEX)`

  > Endeavour 222: emit the 7 kernel arguments of a soa-vector parameter -- PTR, BYTE_SIZE,  >    OFFSET (bytes), START, LENGTH, PITCH, STRIDE -- over ONE device buffer of footprint bytes.  >    The harness view is compact (offset 0, start 0, pitch = length = 4, stride 1), also for a  >    :strided parameter, as for a tensor.  Every member's field array is filled with 0 .. 3.  >    The layout comes from the declared entry's :soa-layout, through the C++ lambda  >    NAME_field_start (src/hoist/common.lisp).  Returns (values next-arg-index allocation).


---
### DEFUN `%L0-EMIT-STRUCT-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ALIASES ARG-INDEX)`

---
### DEFUN `%L0-EMIT-RECORD-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE RECORDS ALIASES ARG-INDEX)`

---
### DEFUN `%L0-EMIT-ARRAY-ARG`
- **Args**: `(STREAM PARAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

---
### DEFUN `%L0-EMIT-SCALAR-ARG`
- **Args**: `(STREAM PARAM-NAME PARAM-TYPE ARG-INDEX)`

---
### DEFUN `%L0-DISPATCH-LOCAL-DIMS`
- **Args**: `(DISPATCH-INFO)`

  > The declared workgroup dims (X Y) from DISPATCH-INFO, defaulting to (1 1) exactly as  >    %l0-emit-dispatch does.  Kept in step with that function on purpose -- the scratch size and  >    the group size must agree about what the workgroup is.


---
### DEFUN `%L0-EMIT-GEOMETRY-CONSTANTS`
- **Args**: `(STREAM DISPATCH-INFO)`

  > Emit the named launch-geometry constants the scratch sizes and the group size are both  >    phrased against.  One place to edit when re-tuning a launch.


---
### DEFUN `GENERATE-KERNEL-ARGUMENTS-WITH-USM`
- **Args**: `(STREAM DECLARED-SIG ALIASES RECORDS CONTEXT-VAR DEVICE-VAR
              DISPATCH-INFO)`

  > Generate kernel argument setup code with DEVICE allocation for cells/tensors.  >    Handles:  >      cell                   — 3 args (ptr, byte-size, offset)  >      local scratch tensor   — 3N+3 args; ptr as nullptr local alloc  >      tensor/vector/matrix   — 3N+3 args; device allocation + host staging mirror  >      def-struct             — 1 arg (aggregate by value, sizeof struct)  >      def-record             — exploded scalar args  >      (array T N)            — 1 arg, passed by value (iota-initialized T[N])  >      scalar/dvec            — 1 arg  >   >    Endeavour 166: binds *L0-STAGING* around the parameter walk and emits ONE host-to-device  >    staging block afterwards, rather than a copy per parameter.  One block because the copies  >    have no ordering constraint between them and a single submit is one round trip instead of  >    N; after the walk because the emitters run before any command list exists.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hoist-l0\package.lisp`

## File: `C:\Users\cperk\Documents\crisp-man\src\hoist\codegen-base.lisp`

### DEFUN `CRISP-TYPE-TO-CPP-TYPE`
- **Args**: `(CRISP-TYPE)`

  > Convert a Crisp type to a C++ type string.  >    Uses string-equal for package-agnostic symbol comparison so that  >    symbols interned in any package (e.g. :crisp.hoist.l0 during metacrisp  >    parsing) are handled correctly.  >    Maps long→int64_t, ulong→uint64_t (64-bit on all platforms).  >    Maps bool→int32_t (endeavour 219: bool is a 4-byte int at the kernel ABI and in a struct field).  >    Fallback: hyphens converted to underscores (safe for C++ identifiers).  >    For (array T N): resolves element type.


---
### DEFUN `FORMAT-CPP-IDENTIFIER`
- **Args**: `(LISP-SYMBOL)`

  > Convert Lisp symbol to C++-safe identifier.


---
### DEFUN `%DVEC-PARSE`
- **Args**: `(TYPE-SYM)`

  > If TYPE-SYM names a device vector type (e.g. USHORT2, FLOAT4), returns  >    (values base-name width) where base-name is a lowercase string (e.g. "ushort")  >    and width is an integer (2, 3, or 4).  Returns NIL if not a device vector type.


---
### DEFUN `%DVEC-CPP-SCALAR-TYPE`
- **Args**: `(BASE-NAME)`

  > Map a Crisp scalar base name (e.g. "ushort") to a C++ <cstdint> type string.


---
### DEFUN `%EMIT-DVEC-TYPEDEF`
- **Args**: `(STREAM TYPE-SYM)`

  > Emit a C++ struct definition for a device vector type (e.g. ushort2).  >    Uses <cstdint> types for the members.  >    Uses 'struct NAME { };' (not typedef struct) so that the type name is in scope  >    inside the body, which is required for the friend operator<< declaration.  >    The operator<< prints space-separated components, matching the HOIST-EXPECT  >    substring-match convention.


---
### DEFUN `%COLLECT-DVEC-TYPES`
- **Args**: `(DECLARED-SIG ALIASES)`

  > Collect all distinct device vector type symbols used in DECLARED-SIG and ALIASES.  >    Checks cell element types from aliases and direct scalar param types.  >    Returns a deduplicated list ordered by first appearance.


---
### DEFUN `GENERATE-CPP-DVEC-TYPEDEFS`
- **Args**: `(STREAM DVEC-TYPES)`

  > Emit C++ typedef structs for all device vector types in DVEC-TYPES.  >    Called from generate-l0-launcher after generate-cpp-typedefs.


---
### DEFUN `RESOLVE-TYPE-ALIAS`
- **Args**: `(TYPE ALIASES)`

---
### DEFUN `CELL-TYPE-P`
- **Args**: `(PARAM-TYPE)`

  > Check if a parameter type is a cell type


---
### DEFUN `CELL-BASE-TYPE`
- **Args**: `(PARAM-TYPE)`

  > Extract the base type from a cell type like (cell int ...)


---
### DEFVAR `*MMA-TEST-DIMS*`

  > (M N K) when --mma-test=M,N,K is passed to the hoist; else NIL.


---
### DEFVAR `*MMA-INPUT-COUNTER*`

  > Per-kernel input-tensor counter for A(0)/B(1) role assignment.


---
### DEFVAR `*MMA-SCALE*`

  > Reference scale factor (--mma-scale=S): expected C = S·(A·B).  Default 1.  >    Used by kernels that fire the MMA more than once per fragment (e.g. accum-op body).


---
### DEFVAR `*HOIST-CURRENT-STRUCTS*`

  > Dynamic variable: list of (def-struct NAME ...) forms from the current  >    metacrisp :structs section.  Bound by each hoister's launcher generator.


---
### DEFUN `%MMA-OUT-DIR-P`
- **Args**: `(DIR)`

  > T if the param direction is an output (&out).


---
### DEFUN `%ARRAY-TYPE-P`
- **Args**: `(TYPE)`

  > Returns T if TYPE is an (array T N) form.


---
### DEFUN `%ARRAY-ELEMENT-TYPE`
- **Args**: `(ARRAY-TYPE)`

  > Returns the element type T from an (array T N) form.


---
### DEFUN `%ARRAY-SIZE`
- **Args**: `(ARRAY-TYPE)`

  > Returns the compile-time size N from an (array T N) form.


---
### DEFUN `%STRUCT-BASE-TYPE`
- **Args**: `(PARAM-TYPE)`

  > Extract the base struct name from PARAM-TYPE (symbol or list form).  >    Endeavour 224: a template struct instance list names its instance (COMPLEX_FLOAT).


---
### DEFUN `RECORD-BASE-TYPE`
- **Args**: `(TYPE)`

  > Extract the base record type symbol from a plain symbol or a list-form like (V-POINT EARNESTNESS 3.0).


---
### DEFUN `FIND-RECORD-DEF`
- **Args**: `(TYPE RECORDS)`

  > Find the def-record entry matching TYPE in RECORDS.  >    TYPE may be a plain symbol or a parameterized list form.


---
### DEFUN `RECORD-TYPE-P`
- **Args**: `(TYPE RECORDS)`

  > Returns true if TYPE refers to a def-record in RECORDS.


---
### DEFUN `TENSOR-TYPE-P`
- **Args**: `(PARAM-TYPE)`

  > Returns T if PARAM-TYPE is a tensor/vector/matrix type specifier.


---
### DEFUN `%TENSOR-COMPACT-EXTENTS-STRIDES`
- **Args**: `(N EXTENTS-LIST)`

  > Returns (values extents strides) for a compact N-dim tensor.  >    Strides are in elements; innermost stride = 1.


---
### DEFUN `%DISPATCH-SYM-TO-CPP-VAR`
- **Args**: `(SYM)`

  > Convert a dispatch param symbol (e.g. 'WIDTH or 'width) to C++ variable name 'width_arg'.


---
### DEFUN `%FIND-STRUCT-DEF`
- **Args**: `(NAME)`

  > Find (def-struct NAME ...) in *hoist-current-structs*.


---
### DEFUN `STRUCT-TYPE-P`
- **Args**: `(TYPE)`

  > Returns T if TYPE names a def-struct in *hoist-current-structs*.  >    Endeavour 224: a template struct instance list names its instance (COMPLEX_FLOAT).


---
### DEFUN `%HOIST-INSTANCE-MANGLED-STRING`
- **Args**: `(HEAD PARAMS)`

  > Endeavour 224: the mangled name of the template instance (HEAD . PARAMS), as the compiler's  >    mangle-template-struct-name spells it: HEAD_P1_P2..., a nested instance spelled the same way.


---
### DEFUN `%HOIST-INSTANCE-STRUCT-NAME`
- **Args**: `(TYPE)`

  > Endeavour 224: when TYPE is a template struct instance list such as (COMPLEX FLOAT) whose  >    instance (def-struct COMPLEX_FLOAT ...) is in *hoist-current-structs*, returns that struct's  >    NAME symbol; else NIL.  Storage handles (tensor, cell, ...) are never instances.


---
### DEFUN `%HOIST-STRUCT-DEF-BY-CPP-NAME`
- **Args**: `(CPP-NAME)`

  > Endeavour 224: the (def-struct NAME ...) in *hoist-current-structs* whose host name (NAME  >    downcased, - as _) is CPP-NAME, or NIL.


---
### DEFUN `%HOIST-MEMBER-TYPE-DEF`
- **Args**: `(MEMBER-TYPE)`

  > Endeavour 224: the struct definition a member type names (a symbol or an instance list), or NIL.


---
### DEFUN `%HOIST-STRUCT-LAYOUT`
- **Args**: `(STRUCT-DEF SCALAR-BYTES-FN)`

  > Endeavour 224: (values size align) in bytes of STRUCT-DEF's host struct under C layout -- each  >    member at its natural alignment, the size rounded up to the largest.  SCALAR-BYTES-FN maps a  >    C++ scalar type string to its size (the hoister's own).  NIL when a member is not a scalar, an  >    array of scalars, or a nested struct.


---
### DEFUN `%HOIST-16BIT-FLOAT-CODEC`
- **Args**: `(TYPE)`

  > Endeavour 225 (BUG 192): when TYPE is a 16-bit float (HALF or BFLOAT16), two values: the names  >    of the C++ helpers that ENCODE a float into its uint16_t storage and DECODE it back.  NIL for  >    any other type.  On both hosts (L0 and CUDA) a 16-bit float is stored as uint16_t, and the  >    helpers come from %hoist-emit-16bit-helpers, so a 16-bit struct member has one spelling and  >    one layout everywhere.  Compared by symbol name: metacrisp symbols live in other packages.


---
### DEFUN `%HOIST-EMIT-16BIT-HELPERS`
- **Args**: `(STREAM)`

  > Endeavour 155, shared by both hoists since 225 (BUG 192): the half / bfloat16 <-> float helpers.  >    A 16-bit float is uint16_t in the generated C++, so a fill must ENCODE (a plain cast stores a  >    small integer bit pattern -- a subnormal) and a print must DECODE.  Emitted BEFORE the struct  >    definitions, whose fill constructors and operator<< call them.  Needs <cstring> (memcpy) and  >    <cstdint>, which both hoists include.


---
### DEFUN `%HOIST-SCALAR-MEMBER-CPP-TYPE`
- **Args**: `(MEMBER-TYPE)`

  > Endeavour 225 (BUG 192): the C++ type of a SCALAR struct member whose type is a symbol.  A 16-bit  >    float is uint16_t (the Crisp names half / bfloat16 are not C++ types); anything else keeps the  >    spelling the struct emitters always used (its name, hyphens to underscores).


---
### DEFUN `%HOIST-MEMBER-PRINT-EXPR`
- **Args**: `(MEMBER-TYPE EXPR)`

  > Endeavour 225 (BUG 192): the C++ expression operator<< prints for EXPR, a member (or array  >    element) of MEMBER-TYPE.  A 16-bit float is decoded to float; anything else prints as is.


---
### DEFUN `%HOIST-FILL-VALUE-EXPR`
- **Args**: `(TYPE VALUE-EXPR)`

  > Endeavour 225 (BUG 192): the C++ expression that stores VALUE-EXPR (a number or an index) into a  >    slot of Crisp TYPE: ENC((float)VALUE) for a 16-bit float, so the slot holds the VALUE rather  >    than its integer bit pattern; otherwise a plain cast to TYPE's C++ type, as before.


---
### DEFUN `%HOIST-STRUCT-FILLABLE-P`
- **Args**: `(STRUCT-DEF)`

  > Endeavour 224: T when every member of STRUCT-DEF can be set from an index -- a scalar, an array  >    of arithmetic scalars, or a nested fillable struct -- so the host struct can have the T(size_t)  >    constructor.  Vector types are not fillable.  16-bit floats are, since 225 (BUG 192): the  >    constructor encodes the index (%hoist-fill-value-expr).


---
### DEFUN `%HOIST-EMIT-STRUCT-FILL-CONSTRUCTORS`
- **Args**: `(STREAM STRUCT-DEF STRUCT-NAME-STR)`

  > Endeavour 224: emits T() = default and explicit T(size_t v), which sets every member to v (the  >    fill convention for a vector / tensor of structs, as for a soa-vector's member arrays), so a  >    harness fill (T)_i works for a struct element.  Nothing when the struct is not fillable.  >    The parameter is crisp_fill_ -- a Crisp member can never be spelled so (v shadowed a member v).


---
### DEFUN `%STRUCT-EMIT-FIELDS`
- **Args**: `(STREAM VAR-PATH MEMBERS ALIASES)`

  > Recursively emit C++ field assignments for a struct variable.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hoist\common.lisp`

### DEFUN `PARSE-METACRISP-FILE`
- **Args**: `(FILEPATH)`

  > Parse a .metacrisp file and return the data structure.  >   >    Endeavor 130 Phase 5: the active hardware profile (only the selected one) travels in as  >    (:hardware-profile (:name "X" ...)) and is returned whole under :hardware-profile.  >   >    NOTE: this file is shared by BOTH hoist backends, so it must not reference anything in a  >    backend package.  Backend-specific caching of profile values belongs in that backend — see  >    %l0-latch-hardware-profile in src/hoist-l0/main.lisp.


---
### DEFUN `METACRISP-KERNELS`
- **Args**: `(METACRISP-DATA)`

  > Extract kernels list from metacrisp data.


---
### DEFUN `METACRISP-ALIASES`
- **Args**: `(METACRISP-DATA)`

  > Extract type aliases from metacrisp data.


---
### DEFUN `METACRISP-STRUCTS`
- **Args**: `(METACRISP-DATA)`

  > Extract struct definitions from metacrisp data.


---
### DEFUN `METACRISP-RECORDS`
- **Args**: `(METACRISP-DATA)`

  > Extract def-record definitions from metacrisp data.


---
### DEFUN `METACRISP-HARDWARE-PROFILE`
- **Args**: `(METACRISP-DATA)`

  > Extract the active hardware profile plist (or NIL) from metacrisp data.  > The plist keeps its :name plus every registered key, e.g.  >   (:name "GPU-A" :COMPUTE-UNITS 132 ...).


---
### DEFVAR `*193-DIE-SITES*`

  > Endeavour 193.  The (:die-sites ...) plist of the .metacrisp being hoisted, or NIL.


---
### DEFVAR `*193-LOG-SITES*`

  > Endeavour 193.  The (:log-sites ...) plist of the .metacrisp being hoisted, or NIL.


---
### DEFUN `%193-READ-METACRISP-SECTION`
- **Args**: `(METACRISP-PATH KEY)`

  > Endeavour 193.  The plist of the top-level (KEY ...) section of the .metacrisp, or NIL.


---
### DEFUN `%193-C-STRING`
- **Args**: `(S)`

  > Endeavour 193.  S as the body of a C string literal (backslashes and quotes escaped).


---
### DEFUN `%193-EMIT-LOG-VALUE`
- **Args**: `(STREAM KIND SLOT-INDEX)`

  > Endeavour 193.  C++ printing one log value: KIND's decoding of 64-bit slot SLOT-INDEX of the  >    message at _logData[_p].


---
### DEFUN `%193-EMIT-LOG-DECODE`
- **Args**: `(STREAM)`

  > Endeavour 193.  C++ that decodes the host copy of the log (uint32_t* _log) with the site table  >    and prints each message as LOG <file>:<line> group <g> local <l>: <message>, then LOG FULL if  >    the launch claimed more than the capacity.


---
### DEFUN `SOA-PARAM-LAYOUT`
- **Args**: `(PARAM)`

  > Endeavour 222: the :soa-layout plan of a declared-signature PARAM, or NIL when PARAM is not a  >    soa-vector.


---
### DEFUN `%SOA-EMIT-LAYOUT-LAMBDA`
- **Args**: `(STREAM BASE PLAN)`

  > Endeavour 222: emits the C++ lambda BASE_field_start(k, pitch) -> uint64_t, the byte start of  >    member K's array for field arrays of PITCH elements; K = the member count gives the footprint.  >    Each array starts at the previous end, aligned up only where the plan's :pad-p says so --  >    the arithmetic of the compiler's %soa-layout-form.


---
### DEFUN `%SOA-MEMBER-CPP-TYPE`
- **Args**: `(P)`

  > Endeavour 222: the C++ type of one :soa-layout member plist P.


---
### DEFUN `%SOA-EMIT-FILL`
- **Args**: `(STREAM BASE HOST-VAR PLAN N ENCODER-FN)`

  > Endeavour 222: emits the harness fill of a soa-vector's HOST-VAR (a uint8_t* mirror): every  >    member's field array gets 0 .. N-1, each value converted to the member type -- through the  >    C++ function ENCODER-FN returns for a 16-bit float type, a plain cast otherwise.


---
### DEFUN `%SOA-EMIT-PRINT`
- **Args**: `(STREAM BASE HOST-VAR PLAN N NAME PREFIX-FN)`

  > Endeavour 222: emits the print of each member's field array of a soa-vector, one line per  >    member: BUFFER NAME.member: v0 v1 ...  PREFIX-FN gives the C++ print prefix of a member type.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\hoist\package.lisp`

## File: `C:\Users\cperk\Documents\crisp-man\src\hoist\source-mode.lisp`

### DEFVAR `*HOIST-KERNEL-SOURCE-MODE*`

  > Endeavour 190: T when crisp-compile asked for --hoist-kernel=source.


---
### DEFVAR `*HOIST-KERNEL-SOURCES*`

  > Endeavour 190: the .crisp paths to embed, in compile order (from --kernel-source=).


---
### DEFVAR `*HOIST-KERNEL-FLAGS*`

  > Endeavour 190: the compile flags to embed, in order (from --kernel-flag=).


---
### DEFVAR `*HOIST-CURRENT-KERNEL-NAME*`

  > Endeavour 190: the kernel being emitted, for the source-mode slot map.


---
### DEFVAR `*HOIST-CURRENT-SIGNATURE*`

  > Endeavour 190: (DECLARED-SIG FULL-SIG ALIASES RECORDS) of the kernel being emitted.


---
### DEFVAR `*HOIST-CURRENT-DISPATCH-INFO*`

  > Endeavour 190: the dispatch-info plist of the kernel being emitted (for the launch-object check).


---
### DEFUN `%HK-EXTRACT-ARGS`
- **Args**: `(ARGS)`

  > Splits the endeavour-190 arguments out of ARGS, setting the *hoist-kernel-...* specials.  >    Returns the remaining arguments (for the hoister's own argument parsing).


---
### DEFUN `%HK-C-STRING`
- **Args**: `(S)`

  > S as a C string literal.


---
### DEFUN `%HK-SOURCE-LITERAL`
- **Args**: `(TEXT)`

  > TEXT as a C++ raw string literal (an escaped ordinary literal if TEXT contains the delimiter).


---
### DEFUN `%HK-EMIT-EMBEDDED-SOURCES`
- **Args**: `(STREAM &OPTIONAL EMIT-WRAPPERS)`

  > File-scope C++: the compile API header, then EMIT-WRAPPERS (a function of STREAM: the hoister's own  >    recording wrappers, if any), then the embedded sources and the flags.


---
### DEFUN `%HK-PARAM-ROLES`
- **Args**: `(PARAM ALIASES RECORDS)`

  > The (BAKED-SLOT ROLE AXIS) of each slot of PARAM, by the layout both hoisters emit against (a  >    cell: pointer, byte size, offset; a tensor: pointer, byte size, offsets, strides, extents, length)  >    -- the layout src/api.lisp %api-roles describes, which is the point: the launcher asks the API and  >    the run proves the two agree.


---
### DEFUN `%HK-SLOT-TOTAL`

  > The number of argument slots the current kernel's launcher was generated for.


---
### DEFUN `%HK-CHECK-ARGUMENT-COUNT`
- **Args**: `(N-ARGS HOISTER)`

  > Refuse to write a source-mode launcher whose own argument list (N-ARGS, as HOISTER built it from  >    the kernel's types) disagrees with the slot count the metacrisp records (%hk-slot-total).  The  >    launcher sizes crisp_slot[] from the metacrisp and indexes it by its own argument numbers, so a  >    disagreement is an out-of-bounds write at run time (BUG 133: a record's array member, recorded  >    as one slot, launched as N -- a segfault on the H100).  Better a hoist-time error naming both.


---
### DEFUN `%HK-EMIT-COMPILE-AND-SLOT-MAP`
- **Args**: `(STREAM TARGET BINARY-LINE)`

  > main()-scope C++: compile the embedded source through the API for TARGET ("spv" / "ptx"), then  >    BINARY-LINE (the hoister's line handing crisp_bin / crisp_bin_size to its runtime), find this  >    launcher's kernel in the result, and build crisp_slot[] -- baked argument index -> the slot the  >    API says -- for EVERY parameter, declared and implicit.


---
### DEFUN `%HK-STRIDED-OCCUPANCY-P`

  > T when the current kernel's group count comes from the occupancy path (:strategy :strided with  >    no tile grid) -- the test both hoisters' dispatch emitters make -- so the launcher has its  >    resident-group capacity to hand the API.


---
### DEFUN `%HK-EMIT-LAUNCH-INPUTS`
- **Args**: `(S VALUE-ARRAY)`

  > C++ that feeds the launch object crisp_L the values this launcher ACTUALLY passed: each declared  >    tensor's extents and each declared scalar, read back from VALUE-ARRAY (indexed by API slot).


---
### DEFUN `%HK-EMIT-SCRATCH-CHECKS`
- **Args**: `(S VALUE-ARRAY &KEY SHARED-OFFSETS)`

  > C++ comparing every scratch parameter's BYTE_SIZE slot value (from VALUE-ARRAY, by API slot) with  >    crisp_launch_param_bytes -- and, with SHARED-OFFSETS (PTX), each local scratch's POINTER slot  >    value with crisp_launch_param_shared_offset.  Sets crisp_bad; counts crisp_scratch.


---
### DEFUN `%HK-REPLACE-ALL`
- **Args**: `(TEXT OLD NEW)`

  > TEXT with every OLD replaced by NEW.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\llvm-bindings.lisp`

### DEFUN `LLVM-BFLOAT-TYPE`

  > LLVM type for Crisp's BFLOAT16.  On SPIR-V this is i16: Intel encodes a bf16  >    cooperative matrix as raw 16-bit integers with the bfloat-ness carried by the MulAdd  >    operands mask (0x40), and emitting a real bfloat type instead requires  >    SPV_KHR_bfloat16, which the BMG driver's SPIR-V reader does not implement.  On every  >    other backend this is the native bfloat.  >   >    Folded in from the overlay, where it was installed by swapping this symbol's  >    symbol-function over the defcfun above.  That shape cannot live in src -- the capture  >    would grab the function it is replacing -- so the defcfun was renamed instead and this  >    defun took the exported name.  Behaviour is unchanged.


---
### DEFCONSTANT `+LLVM-VOID-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-HALF-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-FLOAT-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-DOUBLE-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-INTEGER-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-FUNCTION-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-STRUCT-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-ARRAY-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-POINTER-TYPE-KIND+`

---
### DEFCONSTANT `+LLVM-VECTOR-TYPE-KIND+`

---
### DEFUN `LLVM-TYPE-KIND-IS-POINTER?`
- **Args**: `(TY)`

---
### DEFUN `LLVM-BUILD-ALLOCA`
- **Args**: `(BUILDER TYPE NAME)`

  > Builds a static alloca of TYPE at the TOP of the ENTRY block of the function BUILDER is in, and  >    leaves BUILDER where it was.  Endeavour 184: SROA and mem2reg promote only entry-block allocas,  >    so an alloca built at the insert point inside a branch or loop stayed in memory after -O3.  This  >    is where clang puts them too.  >    Moving a static alloca to the entry block does not change what it means: it never had a fresh  >    address per execution on our GPU targets -- the backends give a non-entry static alloca one fixed  >    frame slot -- and every caller stores its initial value at the original point, after the alloca.


---
### DEFCONSTANT `+LLVM-INT-EQ+`

---
### DEFCONSTANT `+LLVM-INT-NE+`

---
### DEFCONSTANT `+LLVM-INT-UGT+`

---
### DEFCONSTANT `+LLVM-INT-UGE+`

---
### DEFCONSTANT `+LLVM-INT-ULT+`

---
### DEFCONSTANT `+LLVM-INT-ULE+`

---
### DEFCONSTANT `+LLVM-INT-SGT+`

---
### DEFCONSTANT `+LLVM-INT-SGE+`

---
### DEFCONSTANT `+LLVM-INT-SLT+`

---
### DEFCONSTANT `+LLVM-INT-SLE+`

---
### DEFCONSTANT `+LLVM-REAL-OEQ+`

---
### DEFCONSTANT `+LLVM-REAL-OGT+`

---
### DEFCONSTANT `+LLVM-REAL-OGE+`

---
### DEFCONSTANT `+LLVM-REAL-OLT+`

---
### DEFCONSTANT `+LLVM-REAL-OLE+`

---
### DEFCONSTANT `+LLVM-REAL-ONE+`

---
### DEFCONSTANT `+LLVM-REAL-ORD+`

---
### DEFCONSTANT `+LLVM-REAL-UNO+`

---
### DEFCONSTANT `+LLVM-REAL-UEQ+`

---
### DEFCONSTANT `+LLVM-REAL-UGT+`

---
### DEFCONSTANT `+LLVM-REAL-UGE+`

---
### DEFCONSTANT `+LLVM-REAL-ULT+`

---
### DEFCONSTANT `+LLVM-REAL-ULE+`

---
### DEFCONSTANT `+LLVM-REAL-UNE+`

---
### DEFUN `LLVM-TYPE-KIND-IS-ARRAY?`
- **Args**: `(TY)`

  > Returns T if TY is an LLVM array type ([N x T]).


---
### DEFCONSTANT `+LLVM-ATTRIBUTE-FUNCTION-INDEX+`

  > LLVMAttributeFunctionIndex (~0u): attribute index for function-level attributes.


---
### DEFCONSTANT `+LLVM-FAST-MATH-NONE+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-ALLOW-REASSOC+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-NO-NANS+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-NO-INFS+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-NO-SIGNED-ZEROS+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-ALLOW-RECIPROCAL+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-ALLOW-CONTRACT+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-APPROX-FUNC+`

---
### DEFCONSTANT `+LLVM-FAST-MATH-ALL+`

---
## File: `C:\Users\cperk\Documents\crisp-man\src\macros.lisp`

### DEFMACRO `LET`
- **Args**: `(BINDINGS &BODY BODY)`

  > A unified 'let' for Crisp that works in both Kernels and Macros.  >    - It is SEQUENTIAL (like CL:LET*).  >    - It supports Multi-Value-Binding (MVB) destructuring.  >      >    Example:  >      (let ((a 1)  >            (b 2)  >            ((q r) (floor 10 3)))  >        (+ a b q r))  >   >    This macro expands into a nest of CL:LET* and CL:MULTIPLE-VALUE-BIND  >    forms, suitable for execution in the Lisp host (macros/tests).  >      >    When compiling Kernels, the Crisp Compiler intercepts the 'let' symbol  >    directly and uses its own semantic analyzer, ignoring this macro.


---
### DEFMACRO `WHEN`
- **Args**: `(TEST &BODY BODY)`

---
### DEFMACRO `UNLESS`
- **Args**: `(TEST &BODY BODY)`

---
### DEFMACRO `COND`
- **Args**: `(&REST CLAUSES)`

---
### DEFMACRO `RETURN`
- **Args**: `(&OPTIONAL VALUE)`

  > Crisp's special RETURN form. Expands to an explicit-return node.


---
### DEFMACRO `IF+`
- **Args**: `(TEST THEN &OPTIONAL ELSE)`

  > Compile-time conditional. Evaluates TEST at macro-expansion time.  >    Errors if TEST cannot be evaluated (e.g. relies on runtime values).


---
### DEFUN `COMPILER-NO-OP`

  > A no-op function that returns no values.   >    Used as the expansion target for compile-time macros when evaluated in the host environment.


---
### DEFMACRO `C-T-OUTPUT`
- **Args**: `(&REST ARGS)`

  > Compile-Time Output. Evaluates arguments at macro-expansion time and prints them.  >    An argument that cannot be evaluated at compile time (e.g. a runtime variable) is  >    noted in place, per chapter 41, instead of aborting compilation (ADV-006).


---
### DEFMACRO `WITH-PEEK-SCRATCH-COUNTER`
- **Args**: `(&BODY BODY)`

  > Executes body while insulating the global *scratch-cell-counter* from changes.  >    Used for look-ahead scans that shouldn't affect the main codegen counter state.  >    This is critical for single-pass compilation where we scan AND then codegen immediately.


---
### DEFMACRO `DEF-FOREIGN-FUNCTION`
- **Args**: `(C-NAME SIGNATURE &OPTIONAL BACKWARD-NAME)`

  > Endeavor 122 (FFI): declares a foreign (C / device-library) function callable  >    from Crisp kernels. C-NAME is the verbatim C symbol; SIGNATURE is a Crisp  >    arrow spec. The definition is supplied by linking a .bc at compile time.  >   >    Endeavor 123 (FFI-AD): the optional BACKWARD-NAME names a user-supplied Crisp  >    def-function that serves as this foreign function's Vector-Jacobian Product  >    (VJP). When present, the foreign function becomes differentiable: a call to it  >    inside a --differentiate kernel routes its backward pass through BACKWARD-NAME.  >    The VJP's signature is mechanically derived from SIGNATURE (primals ++ seeds  >    for active returns ++ shadow pointers for active-memory inputs => one gradient  >    per active scalar input).  >   >    Example:  >      (def-foreign-function my_add #'(float float => float))  >      (def-foreign-function c_cube #'(float => float) c-cube-bwd)  ;; differentiable  >   >    Expands to a registration call (evaluated during the signatures pass), so the  >    call resolves and codegen emits an external declaration + call. No body is  >    generated here.


---
### DEFMACRO `DEF-FUNCTION`
- **Args**: `(NAME PARAMS &REST BODY-AND-LOCATION)`

  > Defines a new, thread-level Crisp function.


---
### DEFUN `STRICT-VALID-TYPE-P`
- **Args**: `(SPEC)`

---
### DEFMACRO `DEF-KERNEL-EXACT`
- **Args**: `(NAME PARAMS &REST BODY)`

  > Defines a GPU Kernel with exact ABI control (Raw Scalars).  >    - Name must be valid C identifier (no dashes).  >    - No implicit arguments or marshalling by the compiler.  >    - Return type is implicitly NIL (void).


---
### DEFUN `%STORAGE-HANDLE-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if the type-spec refers to a storage handle (cell, tensor, etc.).


---
### DEFUN `%RESOLVE-ALIAS-STRICT`
- **Args**: `(SPEC)`

---
### DEFUN `%RESOLVE-ALIAS-STRICT-CHECKED`
- **Args**: `(SPEC SEEN)`

---
### DEFUN `%INCOMPLETE-STORAGE-HANDLE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if the type-spec is a storage handle missing a required :c-t property.  >    Canonical 6-tuple (tensor elem N addr aln ct) is complete only when addr and aln  >    are both non-nil; canonical 3-tuple (cell elem addr) is complete only when addr  >    is non-nil.  ct always has a default of :last so it's never the incompleteness  >    trigger.


---
### DEFUN `%EXPLODE-KERNEL-ARGS`
- **Args**: `(PARAMS SIGNATURE)`

  > Explodes storage handle parameters into raw scalars.  >    Returns (VALUES exploded-params exploded-signature-types reassembly-bindings).


---
### DEFUN `%PARSE-KERNEL-TYPE-DECLARATIONS`
- **Args**: `(PARAMS DECLARATIONS)`

  > Helper: Parses type declarations and builds a hash map of param -> type.


---
### DEFUN `%STORAGE-HANDLE-INCOMPLETE-ELEMENT`
- **Args**: `(TYPE-SPEC)`

  > If TYPE-SPEC (after alias resolution; an (&out T) wrapper is looked through) is a storage  >    handle -- cell / vector / matrix / tensor -- whose element type is an incomplete struct or  >    record, returns that element type; otherwise NIL.  ADV-014 / ADV-020.


---
### DEFUN `%ALIAS-RESOLVED-STORAGE-HANDLE-P`
- **Args**: `(TYPE-SPEC)`

  > T if TYPE-SPEC (after alias resolution) is a cell / vector / matrix / tensor spec.


---
### DEFUN `%STORAGE-HANDLE-NESTED-ELEMENT`
- **Args**: `(TYPE-SPEC)`

  > If TYPE-SPEC is a storage handle whose element type is itself a storage handle, returns  >    that element type; otherwise NIL.  ADV-015.


---
### DEFUN `%REFUSE-INCOMPLETE-MARSHALL-TARGET`
- **Args**: `(MACRO-NAME TYPE-ALIAS)`

  > ADV-020: signals an error when TYPE-ALIAS -- the type argument of marshall-cell /  >    marshall-tensor -- is a storage handle whose element is an incomplete struct or record.


---
### DEFUN `%ENSURE-STORAGE-STRUCT-INSTANTIATED`
- **Args**: `(BASE PARAMS)`

  > Instantiates the storage-handle struct template BASE for PARAMS (e.g. CELL (DOUBLE :GLOBAL)  >    or STORAGE (:GLOBAL)) unless this compilation has already done so, and returns the mangled  >    struct name (CELL_DOUBLE_GLOBAL).  The marshal macros expand once per kernel parameter per  >    pass; re-evaluating the def-struct each time redefined its MAKE-* constructor macro and SBCL  >    printed a redefinition warning for every one (BUG 022).  >    The guard is *crisp-structs*, not MACRO-FUNCTION: initialize-compiler clears the registry  >    but never CL macros, so a constructor left over from an earlier compilation in the same  >    process must not stop this one from registering the struct.


---
### DEFUN `%VALIDATE-KERNEL-PARAMETERS`
- **Args**: `(PARAMS TYPE-MAP NAME)`

  > Helper: Validates that kernel parameters are complete, not voidp,  >    and that records do not appear in &out position.  >    ADV-015: a storage handle's element may not itself be a storage handle.  >    ADV-014: a storage handle's element must be complete (chapter 21, rule 2).  >    Endeavour 224 (BUG 196): first instantiates every template struct instance in the declared  >    types (TYPE-MAP) -- a def-kernel reaches register-function-signature already exploded.


---
### DEFUN `%CHECK-DIFFERENTIATE-KERNEL-SIGNATURE`
- **Args**: `(NAME SIGNATURE-TYPES DECLARATIONS)`

  > Helper: Enforces kernel requirements when Auto-Differentiation is enabled.  >    Returns T if the kernel should be differentiated, NIL if it is forward-only.


---
### DEFUN `%SPLIT-KERNEL-INPUTS-OUTPUTS`
- **Args**: `(PARAMS SIGNATURE-TYPES)`

---
### DEFUN `%COMPUTE-BACKWARD-KERNEL-PARAMS`
- **Args**: `(FLAT-INPUTS FLAT-INPUT-TYPES OUTPUTS OUTPUT-TYPES RECORD-SUBS-HT
              REC-GRAD-OUT-PARAMS REC-GRAD-OUT-TYPES PKG INPUTS)`

  > Computes the parameter lists and type lists for the backward (gradient) kernel.  > 085: integer tensor inputs now also receive _GRAD outputs, typed as float tensors  > (64-bit integers → double, all others → float). The backward walk still only  > processes float inputs — integer tensor inputs contribute zero gradient.  > Endeavour 224: a vector of structs (AoS) input is differentiable; its _GRAD is a vector of S_ADJ.


---
### DEFUN `%HAS-DIFF-CAPABLE-SCALAR-INPUT-P`
- **Args**: `(FLAT-INPUT-TYPES)`

  > Returns T if flat-input-types contains at least one integer scalar  >    (signed/unsigned), including branded int scalars.  Used by the  >    relaxed gate in %generate-backward-kernel-ast.


---
### DEFUN `%RESOLVE-TENSOR-FORM-CT`
- **Args**: `(TENSOR-FORM TYPE-RESOLVER-FN)`

  > Returns the static :contiguous-term keyword (:last/:first) of TENSOR-FORM,  >    or NIL when it can't be determined.  TYPE-RESOLVER-FN: (sym -> static-type-or-nil).  >    Only works when TENSOR-FORM is a bare symbol (the common case).


---
### DEFUN `%TENSOR-STRIDE-RESOLVE-CT`
- **Args**: `(EXPR TYPE-RESOLVER-FN LOCATION)`

  > Determines the effective CT for expanding a tensor-stride EXPR.  >    Handles both safe and strict variants:  >      - Safe: returns the tensor's static CT, or :last with log:warn if  >        it can't be resolved.  >      - Strict: validates LAYOUT-TAG agrees with the tensor's static CT  >        (when known) and returns the tag-implied CT.


---
### DEFUN `%MAKE-KERNEL-PARAM-TYPE-RESOLVER`
- **Args**: `(PARAMS TYPES)`

  > Returns a closure (sym -> static-type-or-nil) built from the kernel's  >    PARAMS and their declared TYPES.  Used by the AD pre-pass to resolve  >    tensor-stride CT without an env.


---
### DEFUN `%EXPAND-TENSOR-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand TENSOR-STRIDE form.


---
### DEFUN `%EXPAND-GRID-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand GRID-STRIDE form.


---
### DEFUN `%EXPAND-LOOP-VECTOR-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand LOOP-VECTOR-STRIDE form.


---
### DEFUN `%EXPAND-TILE-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand TILE-STRIDE form.


---
### DEFUN `%EXPAND-HARDWARE-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand HARDWARE-STRIDE form.


---
### DEFUN `%EXPAND-WORKGROUP-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand WORKGROUP-STRIDE form.


---
### DEFUN `%EXPAND-LET-STRIDE-OP`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Expand LET form, hoisting tile-load/store binding values out of let-bindings.


---
### DEFUN `%EXPAND-STRIDE-MACROS-IN-FORM-BASE`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Recursively walks FORM and rewrites tensor-stride / grid-stride /  >    loop-vector-stride / tile-stride / hardware-stride / workgroup-stride  >    forms into their expansions.  Endeavor 113: also normalises  >    request-load-tile-at -> load-tile-at and await-request -> nil  >    for the backward pass.  >   >    Endeavour 206: %expand-stride-macros-in-form (below) expands fake-quant first.


---
### DEFUN `%EXPAND-STRIDE-MACROS-IN-FORM`
- **Args**: `(FORM TYPE-RESOLVER-FN LOCATION)`

  > Endeavour 206: expands fake-quant first.  The whole form, because this function's calls to itself  >    may not come back through this definition.


---
### DEFPARAMETER `*AD-VERSIONED-REDUCTIONS*`

  > BUG 100.  The in-place reductions whose result the backward's primal replay re-runs: the  >    all-reduces, which touch nothing but the variable and their scratch.


---
### DEFUN `%AD-FORM-HEAD-NAME`
- **Args**: `(FORM)`

  > The symbol-name of FORM's head, or NIL.


---
### DEFUN `%AD-TREE-HAS-HEAD-P`
- **Args**: `(SYM TREE)`

  > T if some list inside TREE (or TREE itself) has SYM as its head -- in an ANF body that is a  >    binding of SYM, since a variable is never called.


---
### DEFUN `%AD-TREE-MENTIONS-P`
- **Args**: `(SYM TREE)`

  > T if SYM occurs anywhere in TREE.


---
### DEFUN `%AD-MULTI-VALUE-BINDING-SHAPE-P`
- **Args**: `(FORM)`

  > T if FORM looks like a flat-ANF multi-value binding (V1 V2 .. expr).


---
### DEFUN `%AD-VERSIONABLE-P`
- **Args**: `(V REST)`

  > BUG 100.  May V be versioned, given REST (the flat-ANF forms after the write)?  Not if a later form  >    rebinds it, nor if it appears in a later multi-value binding (see the section header).


---
### DEFUN `%AD-VERSION-SYM`
- **Args**: `(V N)`

  > The Nth version of variable V: V%VN.


---
### DEFUN `%AD-VERSION-IN-PLACE-WRITES`
- **Args**: `(FLAT-ANF)`

  > BUG 100.  Versions the top-level in-place scalar writes of FLAT-ANF (see the section header).  >    Returns (values NEW-FLAT-ANF REPLAY-STATEMENTS), the latter an alist (VERSION-SYM . STATEMENT) of  >    the reductions the primal replay must re-run, in order.


---
### DEFVAR `*225-TOP-LEVEL-REPLAY*`

  > Endeavour 225 (BUG 209): the top-level fill statements the kernel's primal replay must re-run, an  >    alist ((PRECEDING-BINDING-SYM ...) . STATEMENT) in forward order -- the binding symbols nearest  >    first.  Set by %gbw-assemble-backward (%225-plan-top-level-replay), consumed by  >    %ad-assemble-primal-replay.


---
### DEFUN `%AD-ASSEMBLE-PRIMAL-REPLAY`
- **Args**: `(BINDINGS STMTS BODY)`

  > BUG 100.  The backward's primal replay around BODY: a LET of BINDINGS, SPLIT after each version  >    symbol's binding so the reduction in STMTS (VERSION-SYM . STATEMENT) re-runs exactly there --  >        (let (b1 .. (V%V1 V)) (reduce-warp #'+ V%V1 0.0) (let (..rest..) BODY))  >    A statement whose version binding was dropped from the replay (an unreplayable dependency) cannot  >    run and is skipped -- every later binding reading it was dropped with it.  >    Endeavour 225 (BUG 209): the top-level tile fills planned in *225-top-level-replay* are merged in,  >    each keyed to the nearest preceding binding that IS in the replay, and every statement is placed  >    by its key's position (a stable sort keeps forward order).  A fill none of whose preceding  >    bindings is replayed is refused: dropping it would bring the silent wrong gradient back.


---
### DEFUN `%BKG-PREPARE-BODY`
- **Args**: `(RAW-BODY RECORD-SUBS-HT RECORD-TYPE-HT INPUTS INPUT-TYPES)`

  > The kernel body as the AD walk will see it: record accessors substituted, matrix-multiply-tile-stride  >    pre-lowered, and stride macros expanded.


---
### DEFUN `%BKG-REFUSE-IF-NOTHING-DIFFERENTIABLE`
- **Args**: `(NAME FLAT-INPUTS FLAT-INPUT-TYPES DIFF-FLAT-INPUTS
              STRUCT-SHADOW-INFO)`

  > Refuses kernel NAME when it has inputs but none that can carry a gradient.


---
### DEFUN `%BKG-STRUCT-SHADOW-TABLE`
- **Args**: `(STRUCT-SHADOW-INFO FLAT-ANF)`

  > Struct-at-boundary shadows as an EQ table PARAM -> (SHADOW-INFO . LEAVES), with FLAT-ANF's  >    intermediates registered against it; NIL when there are no shadows.


---
### DEFUN `%BKG-RECORD-PARAM-FIELD-ADJS-TABLE`
- **Args**: `(RECORD-SUBS-HT PKG)`

  > Endeavor 103 Phase A: each record parameter -> ((FIELD-NAME . FIELD_ADJ) ...), so record-at-boundary  >    accessor calls route adjoints into the SROA'd field's adjoint; NIL when there are no record params.


---
### DEFUN `%BKG-FIX-UP-WALK`
- **Args**: `(RAW-BACKWARD-WALK GRAD-CELL-SYMS STRUCT-SHADOW-INFO)`

  > The backward walk's three fix-ups, in order: record grad-cell emissions, leaf-adjoint bindings for  >    struct shadows, and struct-shadow writes.


---
### DEFUN `%BKG-KERNEL-FORM`
- **Args**: `(BWD-NAME BWD-PARAMS BWD-TYPES EXPLODED-PARAMS EXPLODED-TYPES
              BODY-FORMS)`

  > The emitted backward kernel: register BWD-NAME's declared signature, then a def-kernel-exact whose  >    body is BODY-FORMS followed by (return).


---
### DEFVAR `*224-BACKWARD-INPUTS*`

  > Endeavour 224: the inputs of the kernel whose backward is being built (bound by the  >    %generate-backward-kernel-ast wrapper), or :UNKNOWN outside one.


---
### DEFUN `%GENERATE-BACKWARD-KERNEL-AST-BASE`
- **Args**: `(NAME PARAMS SIGNATURE-TYPES RAW-BODY)`

  > Generates the def-kernel-exact AST for the backward (gradient) pass.  >    Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-  >    boundary accessor calls route adj into the SROA'd field's adj sym.  >    Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /  >    loop-vector-stride) in the kernel body so AD walks the expansion.  >    Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings  >    too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`  >    is bound in the backward body instead of dangling as "Unknown variable M".  >    Endeavour 223: soa member views are canonicalized to member reads/writes before ANF, and  >    get-struct copies of a soa-vector input to member reads, and a scratch soa-vector to one  >    scratch vector per member.  >   >    BUG 212: the body is versioned by %bug212-version-scalar-writes before ANF (a scalar set! inside a  >    loop, a conditional or a nested scope, read after it).  >   >    Endeavour 224: the body before 224; %generate-backward-kernel-ast (below) canonicalizes the  >    signature types, inlines AoS member reads and scalarizes struct values, then calls this.


---
### DEFUN `%GENERATE-BACKWARD-KERNEL-AST`
- **Args**: `(NAME PARAMS SIGNATURE-TYPES RAW-BODY)`

  > Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each  >    def-struct template instance instantiated on demand, given its shadow, and named by its  >    instance symbol -- rewrites (m~ (~ av i)) on a vector of structs AV to (m~ av i)  >    (%224-inline-aos-member-reads), scalarizes struct values (%224-scalarize-struct-values), and  >    builds the backward kernel as before, with *224-backward-inputs* bound to its inputs.


---
### DEFUN `%FOREIGN-C-NAME`
- **Args**: `(SYM)`

  > C name to emit for a foreign-function symbol. Verbatim when the symbol was  >    written with any lowercase character (i.e. escaped, like |myFunc|), otherwise  >    downcased -- the common case, since unescaped Lisp symbols are uppercased on  >    read while C library names are typically lowercase.


---
### DEFUN `PARSE-KERNEL-SIGNATURE`
- **Args**: `(NAME PARAMS BODY)`

  > Parses kernel parameters and body, performing validation and type extraction.  >    Returns (values exploded-params exploded-types reassembly-bindings raw-body other-decls).


---
### DEFMACRO `DEF-KERNEL`
- **Args**: `(NAME PARAMS &REST BODY)`

  > Defines a GPU Kernel (Entry Point).  >      >    Constraint: All parameter types MUST be complete.  >    Incomplete types (missing compile-time properties) are forbidden at the kernel boundary  >    because the host must know the exact layout to marshall arguments.


---
### DEFMACRO `DEF-GRID-FUNCTION`
- **Args**: `(NAME PARAMS &REST BODY)`

  > Defines a grid-level function.  >    Grid functions have a dispatch-level context in their body: they can call both  >    thread-level (def-function) and grid-level functions.  >   >    Unlike def-function:  >    - Cannot return values (void).  >    - Cannot be called from def-function (thread-level context).  >   >    Unlike def-kernel:  >    - Lisp-style naming allowed (dashes ok, case-insensitive).  >    - Supports &optional and &key parameters.  >    - Not an entry point; cannot be enqueued by the host directly.


---
### DEFMACRO `WITH-STRUCT-ACCESSORS`
- **Args**: `(STRUCT-TYPE BINDINGS &BODY BODY)`

  > Iterates over the members of a struct type, binding accessor symbols to the provided variables.  >    Bindings: (aos-var [soa-var] [:access type])  >    Returns a PROGN containing the expanded body forms.


---
### DEFUN `%RESOLVE-HANDLE-ELEMENT-ACCESSOR`
- **Args**: `(SPEC)`

  > Endeavour 206.  SPEC with an accessor element resolved, as in (vector (base T) ...), so that the  >    compiler and the metadata both see the real type.


---
### DEFMACRO `DEF-TYPE`
- **Args**: `(NAME TYPE-SPEC)`

  > Defines a type alias.  >    Example: (def-type T int)


---
### DEFMACRO `DEF-HARDWARE-PROFILE`
- **Args**: `(NAME &REST PROPLIST)`

  > Endeavor 130: define a named hardware profile — a property list describing a  >    target's capabilities and limits (SIMD width, register file, shared memory,  >    work-group bounds, MMA shapes, ...) that the compiler uses for validation and,  >    later, optimization.  See docs/topology.md.  Keys and values are validated at  >    compile-toplevel time; unknown keys and malformed values are compile errors.


---
### DEFUN `%PARSE-CT-LITERAL`
- **Args**: `(VALUE)`

  > If VALUE is a symbol whose name looks like a typed numeric literal (e.g. 2.0F,  >    100UC), parse and return the underlying number.  Otherwise return VALUE unchanged.


---
### DEFUN `%GENERATE-STRUCT-ACCESSOR`
- **Args**: `(MEMBER-SPEC NAME PKG RUNTIME-INDEX)`

  > Helper: Generates accessor (and setter) for a single struct member.  >    Returns (values accessor-form new-runtime-index).  >    Fix: typed-literal symbols in :c-t defaults are resolved to their numeric values.


---
### DEFUN `%GENERATE-RAW-ACCESSOR`
- **Args**: `(MEMBER-SPEC NAME PKG RUNTIME-INDEX)`

  > Helper: Generates raw accessor for a runtime struct member.  >    Returns (values accessor-form new-runtime-index).


---
### DEFMACRO `DEF-STRUCT`
- **Args**: `(NAME &REST MEMBERS)`

  > Defines a new Crisp struct type. Supports brand declarations.


---
### DEFUN `%CT-RESOLVE-VALUE`
- **Args**: `(VALUE)`

  > Resolve VALUE to a Lisp number if it is a typed-literal symbol (e.g. 2.0F, 100UC).  >    SBCL reads suffix-notation literals as symbols; this converts them to the  >    underlying number so :c-t default accessors have the right return type.  >    Returns VALUE unchanged if it is not a recognisable typed literal.


---
### DEFMACRO `DEF-RECORD`
- **Args**: `(NAME &REST MEMBERS)`

  > Defines a new Crisp record type (virtual struct). Supports brand declarations.


---
### DEFMACRO `DEF-DERIVED-TYPE`
- **Args**: `(NEW-NAME ORIGINAL-TYPE &KEY (SUBST NIL SUBST-P))`

  > Defines a new derived type from an existing type.  >   >    Parameters:  >    - new-name: Symbol for the new type  >    - original-type: Type to derive from (must exist)  >    - :subst: Substitution mode - :no, :equal, :descendant, :ancestor  >   >    Automatically generates:  >    - make-<new-name> constructor (for structural types)  >    - as-<new-name> and as-<original> casting functions  >    - is-<new-name>? type predicate  >    - Property accessors (for struct types) - delegates to base type accessors  >   >    Example:  >      (def-derived-type meters float :subst :ancestor)


---
### DEFMACRO `DEF-SETTER`
- **Args**: `(NAME ARGS &BODY BODY)`

  > Defines a setter function (which is just a def-function but semantically intended for use with set!).  >    The return type is determined by the body.


---
### DEFMACRO `SETF`
- **Args**: `(PLACE VALUE &REST PAIRS)`

  > Custom setf implementation mapping (setf (f x) y) to (f_set! x y).


---
### DEFUN `%193-ASSERT-MESSAGE`
- **Args**: `(ARGS)`

  > Endeavour 193.  The compile-time strings among an assert's ARGS, joined by spaces, or NIL.


---
### DEFMACRO `R-T-ASSERT`
- **Args**: `(TEST &REST ARGS)`

  > Asserts that TEST is true at runtime; if not, the thread dies (see die).  Compiled ONLY under  >    --runtime-checks (or --logging-output); otherwise it disappears, test and all.  Its compile-time  >    string arguments become the die site's message; under --logging-output the whole message,  >    runtime values included, is written to the log first.


---
### DEFMACRO `C-T-ASSERT`
- **Args**: `(CONDITION MESSAGE)`

  > Compile-Time Assertion.


---
### DEFMACRO `R-T-ASSERT-0`
- **Args**: `(TEST &REST ARGS)`

  > r-t-assert evaluated by GLOBAL thread 0 only (when-thread-is 0).  For conditions every thread  >    sees the same way -- lengths, dispatch geometry.  Compiled only under --runtime-checks.


---
### DEFMACRO `R-T-OUTPUT`
- **Args**: `(&REST ARGS)`

  > Writes one message, made of ARGS (compile-time strings and scalar values), into the log.  Only  >    under --logging-output; otherwise it disappears along with its arguments.  Engaged by EVERY  >    thread -- choose who logs with a guard (when-thread-is, when-thread-in-group-is, ...).


---
### DEFMACRO `R-T-OUTPUT-0`
- **Args**: `(&REST ARGS)`

  > r-t-output from GLOBAL thread 0 only (when-thread-is 0): one message per launch.


---
### DEFMACRO `IS-LOGGING?`

  > True at compile time when compiling with --logging-output.  Use with if+ / when+.


---
### DEFMACRO `IS-RUNTIME-CHECKING?`

  > True at compile time when compiling with --runtime-checks (and so also under --logging-output).


---
### DEFMACRO `MARSHALL-CELL`
- **Args**: `(TYPE-ALIAS BYTE-SIZE PTR OFFSET)`

  > Marshals raw kernel arguments into a Cell struct.  >    Usage: (marshall-cell out-c byte-size ptr offset)


---
### DEFMACRO `%MARSHALL-TENSOR`
- **Args**: `(TYPE-ALIAS BYTE-SIZE PTR &REST FLAT-ARGS)`

  > Internal workhorse: assembles a tensor struct from flat positional scalar args.  >    Form: (%marshall-tensor type byte-size ptr off0..N-1 str0..N-1 ext0..N-1 length)  >    flat-args must contain exactly 3N+1 values: N offsets, N strides, N extents, 1 length.  >    Used by %explode-kernel-args, marshall-vector, marshall-matrix, and marshall-tensor.


---
### DEFMACRO `MARSHALL-TENSOR`
- **Args**: `(TYPE-ALIAS BYTE-SIZE PTR &REST KWARGS)`

  > Assembles a tensor struct from keyword-grouped scalar args.  >   >    Form:  >      (marshall-tensor type byte-size ptr  >        :offsets (o0 o1 ... oN-1)  >        :strides (s0 s1 ... sN-1)  >        :extents (e0 e1 ... eN-1)  >        :length  len)  >   >    type-alias must be a fully-specified tensor (or expanded vector/matrix) type.  >    Each sublist must contain exactly N elements matching the tensor arity.  >    All four keywords are required.


---
### DEFMACRO `MARSHALL-VECTOR`
- **Args**: `(TYPE-ALIAS BYTE-SIZE PTR OFF_0 STR_0 EXT_0 LENGTH)`

  > Assembles a vector (tensor N=1) from 6 flat scalar args.  >    type-alias must be a fully-specified vector or tensor N=1 type.  >    Delegates to %marshall-tensor after validating N=1.


---
### DEFMACRO `MARSHALL-MATRIX`
- **Args**: `(TYPE-ALIAS BYTE-SIZE PTR OFF_0 OFF_1 STR_0 STR_1 EXT_0 EXT_1
              LENGTH)`

  > Assembles a matrix (tensor N=2) from 9 flat scalar args.  >    type-alias must be a fully-specified matrix or tensor N=2 type.  >    Delegates to %marshall-tensor after validating N=2.


---
### DEFMACRO `SET-DERIVED`
- **Args**: `(ANCESTOR-TYPE DESCENDANT-TYPE)`

  > Links two existing struct types in a type hierarchy.  >    The descendant can implicitly pass where the ancestor is expected.  >    Generates as-<ancestor> and as-<descendant> casting functions.  >   >    Syntax: (set-derived ancestor-type descendant-type)  >   >    Requirements:  >    - Both types must be structs (or derived from structs)  >    - Ancestor size <= Descendant size  >    - Shape compatible (flattened data members match in type and byte offset)  >    - No cycles in the type DAG


---
### DEFMACRO `BRAND`
- **Args**: `(&REST ARGS)`

  > Catches invalid usage of BRAND outside of DEF-STRUCT or DEF-RECORD.


---
### DEFMACRO `MAKE-ASYNC-BARRIER`
- **Args**: `(&KEY MODE)`

  > Creates an async global->local data-movement barrier.  :mode (:linear/:block) selects  >    the DMA path; omitted => arch-automatic (NVIDIA sm_90+ :block, else :linear; Intel always  >    :linear).  (:type was removed with def-topology — Endeavor 137.)  The analyzer  >    (analyze-make-async-barrier-expression) handles the real semantics and validation — this  >    stub just returns 0 for any CL-level macroexpansion that reaches it.


---
### DEFMACRO `ARRIVAL-SYNC-HANDLE-COUNTER`
- **Args**: `(OBJ)`

---
### DEFMACRO `ARRIVAL-SYNC-HANDLE-COUNT`
- **Args**: `(OBJ)`

---
### DEFMACRO `MAKE-ARRIVAL-SYNC`
- **Args**: `(COUNT)`

  > Creates an arrival sync handle using a global atomic counter.


---
### DEFMACRO `SYNC-ARRIVE`
- **Args**: `(HANDLE)`

  > Puts one unit into the sync bucket.


---
### DEFMACRO `SYNC-WAIT`
- **Args**: `(HANDLE)`

  > Blocks until count units have been put into the sync bucket.  The spin is the compiler-internal  >    %while (endeavour 200); under --differentiate sync-wait is opaque to ANF and has its own VJP.


---
### DEFMACRO `ORDERED-WORKGROUP-ID`

  > (ordered-workgroup-id) -> ulong in [0, NT), NT the launch's workgroup count.  An in-order ticket: the  >    first workgroup to reach the call gets 0, so every workgroup with a smaller ticket has already  >    STARTED -- what makes a decoupled look-back deadlock-free.  Thread 0 takes the ticket from a global  >    counter and broadcasts it through a workgroup-local cell, so the form holds a barrier and is refused  >    under divergent control.  The workgroup that takes the LAST ticket puts the counter back to 0 (every  >    other workgroup has taken its ticket by then), so the next launch in the program starts at 0 again  >    even though global scratch is zeroed only once.


---
### DEFMACRO `LOOK-BACK-SCAN`
- **Args**: `(VALUE TILE)`

  > (look-back-scan VALUE TILE) -> the EXCLUSIVE prefix of VALUE over the earlier tiles, per thread: thread i  >    of tile t gets sum over u < t of thread i's VALUE in tile u.  VALUE is a 32-bit uint, int or float;  >    TILE is the workgroup's (ordered-workgroup-id).  Every thread of the workgroup must call it -- a lane  >    left unpublished stalls every later tile -- so it starts with a sync-workgroup, which makes the  >    barrier checks refuse a divergent call site.  >   >    Decoupled look-back over one status word per thread in the grid (:match-global-size, global, zeroed  >    once): word = (tag << 32) | bits(value), tag = epoch*4+1 for a tile's own AGGREGATE, epoch*4+2 for its  >    INCLUSIVE prefix.  Tile 0 publishes inclusive at once; tile t publishes its aggregate, walks back  >    adding aggregates until it meets an inclusive word, then publishes its inclusive.  The wait for a  >    predecessor's word is the %while -- it ends only because every predecessor has started (the ticket's  >    order), which is why an author cannot write it and the compiler hides it here.  >   >    Relaunch: the epoch cell starts at 0.  The LAST tile, after every one of its lanes has published its  >    inclusive word (the second barrier), adds 1 -- by then every tile has read the epoch, since each  >    inclusive word in the chain was published after its tile read it.  The next launch's words carry new  >    tags, so the old words never match and nothing is re-zeroed.  One call per launch per occurrence:  >    inside a loop a fast tile would overwrite a slot a slow tile is still reading.


---
### DEFMACRO `AWAIT`
- **Args**: `(BARRIER)`

  > Awaits an async barrier.


---
### DEFUN `%RING-COUNT-FROM-KEYS`
- **Args**: `(OP KEY-ARGS)`

  > Extract + validate :ring-count from a make-scratch-*-ring key list.  Must be a positive  >    compile-time integer (it becomes a scratch dimension, which cannot be a runtime value).


---
### DEFMACRO `MAKE-SCRATCH-VECTOR-RING`
- **Args**: `(ELEM DIM &REST KEY-ARGS)`

  > A ring of :ring-count vectors of length DIM — one rank-2 scratch tensor (ring-count DIM).  >    Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a vector.


---
### DEFMACRO `MAKE-SCRATCH-MATRIX-RING`
- **Args**: `(ELEM DIMS &REST KEY-ARGS)`

  > A ring of :ring-count matrices of shape DIMS — one rank-3 scratch tensor (ring-count . DIMS).  >    Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a matrix.


---
### DEFMACRO `MAKE-SCRATCH-TENSOR-RING`
- **Args**: `(ELEM DIMS &REST KEY-ARGS)`

  > A ring of :ring-count tensors of shape DIMS — one rank-(1+N) scratch tensor (ring-count . DIMS).  >    Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a rank-N tensor.


---
### DEFMACRO `LOAD-TILE`
- **Args**: `(SRC TILE GRID-LIST &REST KEY-ARGS)`

  > Helper macro to automatically compute grid index offsets dynamically  >    by scaling the incoming grid-coords by the extents of the tile.


---
### DEFMACRO `STORE-TILE`
- **Args**: `(TILE DEST GRID-LIST &REST KEY-ARGS)`

  > Helper macro to automatically compute grid index offsets dynamically  >    by scaling the incoming grid-coords by the extents of the tile.


---
### DEFMACRO `POSITION-TILE-AT`
- **Args**: `(TILE PARENT GRID-LIST)`

  > Sets the tile to view a sub-region of the parent tensor at the specified coordinates.  >    Updates the tile's parent and offset metadata in place without transferring data.


---
### DEFMACRO `POSITION-TILE`
- **Args**: `(TILE PARENT GRID-LIST)`

  > Sets the tile to view a sub-region of the parent tensor at the specified grid coordinates.  >    Updates the tile's parent and offset metadata in place without transferring data.


---
### DEFUN `%COLLECT-MULTI-VALUE-ANF-BINDINGS`
- **Args**: `(ANF-BODY)`

  > The genuine MULTI-VALUE LET bindings in ANF-BODY, as the very cons cells that  >    flatten-anf-body will go on to push into flat-anf.  >   >    Endeavor 145 P1.  A multi-value binding CANNOT be recognized by shape once the body  >    is flattened: flatten-anf-body (src/anf-transform.lisp:369) pushes real LET bindings  >    and bare statement forms into the same flat list, and they are structurally  >    identical.  `(M N (outer-dimensions A B))` is a binding; `(load-tile-at A tile (0))`  >    and `(set! acc (+ acc x))` are statements — yet all three are "symbols then a cons".  >    Matching on shape misreads the statements as bindings and splices them into a LET,  >    which is how the first cut of this broke 111/14 and 111/15.  >   >    So identify bindings where the distinction still EXISTS — walking the pre-flatten  >    ANF, where a binding is by construction an element of a LET's binding list — and let  >    the caller match by EQ.  This mirrors flatten-anf-body's own walk exactly.


---
### DEFUN `%VJP-FORM-MENTIONS-ANY-P`
- **Args**: `(FORM SYMS)`

  > T when FORM references any symbol in SYMS.


---
### DEFUN `%COLLECT-FORWARD-PRIMAL-BINDINGS`
- **Args**: `(FLAT-ANF ANF-BODY)`

  > The forward primal bindings replayed at the head of a backward kernel.  >   >    Endeavor 145 P1.  This was an inline LOOP inside %generate-backward-kernel-ast that  >    collected only TWO-element ANF forms `(sym expr)`.  A Crisp MULTI-VALUE binding  >    flattens to a THREE-or-more element form — `(M N (outer-dimensions A B))` — so it  >    was silently dropped and every var it bound was unbound in the backward body  >    ("Unknown variable M").  Both shapes are valid Crisp LET bindings (Crisp's LET  >    supports multiple-value binding directly), so both belong in the replay LET.  >   >    The two-element rule is preserved VERBATIM from the original so existing kernels  >    replay byte-identically; multi-value bindings are added by EQ against  >    %collect-multi-value-anf-bindings (never by shape — see its docstring).  >   >    Filtering FLAT-ANF rather than appending the multi-value bindings keeps them in  >    SOURCE ORDER, so a later binding may still reference an earlier one.


---
### DEFUN `%227-FAIL`
- **Args**: `(CONTROL &REST ARGS)`

  > Endeavour 227.  Signals an error whose message is CONTROL formatted with ARGS, printing the user's  >    forms as they wrote them: in :crisp-language and lower case, so (- n 1) rather than  >    (- CRISP-LANGUAGE::N 1).


---
### DEFUN `%227-NAMES-A-CALL-P`
- **Args**: `(X)`

  > Endeavour 227.  True when X, the FIRST element of a list of ids, names something callable -- a Lisp  >    function or macro, a special operator, a Crisp analyzed form or builtin, or a def-function -- rather  >    than a value.  It is how (when-thread-is (- n 1) ...) is told from per-dimension ids (x 5): the  >    former is a computed one-id that needs a list of its own, ((- n 1)).


---
### DEFUN `%227-ELECTION-IDS`
- **Args**: `(FORM-NAME IDS BODY)`

  > Endeavour 227.  Parses the id argument IDS of the election FORM-NAME (a string, for messages), whose  >    body is BODY.  Returns (VALUES :ONE id) for one id -- an atom, or a one-element list ((- n 1)) --  >    or (VALUES :PER-DIM ids) for a list of 2 or 3 per-dimension ids.  Refuses: no ids or more than three;  >    a list headed by a function name (a bare computed id, which would read as several ids); and the  >    pre-227 flat spelling (when-thread-is 3 2 ...), spotted as a body that starts with an integer.


---
### DEFUN `%227-WARP-LANE-ID`
- **Args**: `(LANE)`

  > Endeavour 227.  The lane expression of (when-thread-in-warp-is LANE ...): an atom, or the one element  >    of a one-element list (a computed lane in a list of its own, ((- n 1))).  Lanes are numbered in one  >    dimension, so a longer list is refused.


---
### DEFUN `%227-LOCAL-COORDINATES-TEST`
- **Args**: `(IDS)`

  > Endeavour 227.  The condition for (when-thread-in-group-is (x y [z]) ...): the LINEAR local id equals  >    the coordinates' linear index x + lsx*(y + lsy*z), with x and y range-checked so an out-of-range  >    coordinate cannot alias another thread.  Never a comparison against (get-local-id d): BUG 079.


---
### DEFUN `%227-LINEAR-GROUP-ID-FORM`

  > Endeavour 227.  The linear workgroup id, wg0 + ng0*(wg1 + ng1*wg2), as a ulong form.  Shared by  >    when-group-is (one id) and when-is-last-workgroup ((wg) binding).


---
### DEFUN `%227-CHECK-LAST-WORKGROUP-BINDINGS`
- **Args**: `(BINDINGS)`

  > Endeavour 227.  Refuses a when-is-last-workgroup BINDINGS that is not () or a list of 1 to 3 names.


---
### DEFUN `%227-LAST-WORKGROUP-BODY`
- **Args**: `(BINDINGS BODY)`

  > Endeavour 227.  BODY of when-is-last-workgroup with BINDINGS bound to the elected group's ids: none,  >    (wg) its linear id, or (gx gy [gz]) its (get-workgroup-id d).


---
### DEFMACRO `WHEN-THREAD-IN-WARP-IS`
- **Args**: `(LANE &BODY BODY)`

  > Runs BODY only in lane LANE of EVERY warp -- a per-WARP election.  LANE is one id (lanes are  >    numbered in one dimension): an atom, or a computed lane in a list of its own, ((- n 1)).  >    A warp collective in BODY is refused: only one lane arrives.  See 175 spec 06, errors/04.


---
### DEFMACRO `WHEN-THREAD-IN-GROUP-IS`
- **Args**: `(IDS &BODY BODY)`

  > Runs BODY only in the given thread of EVERY workgroup -- a per-WORKGROUP election.  >    (when-thread-in-group-is id ...) compares the LINEAR local id (get-local-linear-id);  >    (when-thread-in-group-is (x y) ...) and (x y z) name the thread's local coordinates.  >    sync-workgroup in BODY is refused: only one thread arrives.  See 175 spec 07, errors/03.


---
### DEFMACRO `WHEN-GROUP-IS`
- **Args**: `(IDS &BODY BODY)`

  > Runs BODY in EVERY thread of the given workgroup -- a per-LAUNCH election of a whole workgroup.  >    (when-group-is id ...) compares the LINEAR group id, wg0 + ng0*(wg1 + ng1*wg2);  >    (when-group-is (x y) ...) and (x y z) name the group's coordinates (get-workgroup-id d).  >    Every thread of the elected group enters, so a sync-workgroup in BODY is legal -- as long as the  >    ids are workgroup-uniform (literals, or values the compiler can prove uniform).  227 specs 03, 04, 09.


---
### DEFMACRO `WHEN-THREAD-IS`
- **Args**: `(IDS &BODY BODY)`

  > Runs BODY only in the given thread of the whole launch -- a per-LAUNCH election.  >    (when-thread-is id ...) compares the LINEAR global id (get-global-linear-id: workgroup-major,  >    flat_wg * lws_total + flat_lid, so it equals the row-major index only in 1-D);  >    (when-thread-is (x y) ...) and (x y z) compare each dimension's (get-global-id d).  >    Ids are any expressions; a computed one-id goes in a list of its own, ((- n 1)).  >    sync-workgroup in BODY is refused (divergent).  See 193 specs 50-52, 227 specs 05-07.


---
### DEFMACRO `WHEN-IS-LAST-WORKGROUP`
- **Args**: `(BINDINGS &BODY BODY)`

  > Runs BODY in every thread of the ONE workgroup that reaches this point LAST; every other workgroup  >    falls through and retires (ideal_001 "when-is-last-workgroup").  BINDINGS names the elected  >    group's ids: () for none, (wg) for its linear id, (gx gy) / (gx gy gz) per dimension.  >    Every thread's earlier writes are visible to the elected group (each thread fences, the group  >    barriers, thread 0 draws a ticket, the elected group fences again), so BODY can read what every  >    workgroup wrote.  A collective in BODY is legal: the whole elected group enters.  It is itself a  >    collective (it holds barriers), so it cannot sit under a thread-divergent condition.  >    The ticket is grid-reduce!'s last-man election (%last-workgroup-ticket-form); each call site  >    holds its own counter, which the elected group puts back to 0 for the next launch.  227 specs 20-23.


---
### DEFMACRO `SET-ACCUM`
- **Args**: `(OPERANDS ACCUM)`

  > Declares ACCUM the accumulator type of OPERANDS, a type or a list of two types.  >    Syntax: (set-accum q-a q-a-accum) or (set-accum (q-act q-wt) q-dot).  >    Requirements:  >    - All types are numeric.  >    - ACCUM holds a full product: at least the sum of the operand widths.  >    - ACCUM is signed if either operand is.


---
### DEFMACRO `DEF-QINT`
- **Args**: `(NAME &KEY BASE ACCUM)`

  > Defines the quantized integer type NAME and its accumulator NAME-ACCUM, with (to-NAME ..).  >    real = scale * q, and the scale is a runtime value the author passes where it is needed.  >    Syntax: (def-qint q-a :base char :accum int)  >    Requirements:  >    - :base and :accum are integer types.  >    - :accum holds a full product of two base values.  >    Two def-qints never mix, even with identical parameters: the scale belongs to the data.


---
### DEFMACRO `DEF-QINT-PRODUCT`
- **Args**: `(NAME OPERANDS &KEY ACCUM)`

  > Declares NAME the accumulator of the product of two def-qint types, which is what lets them be  >    multiplied.  Argument order matters.  >    Syntax: (def-qint-product q-dot (q-act q-wt) :accum int)


---
### DEFUN `REGISTER-MICROFLOAT-BLOCK`
- **Args**: `(NAME BASE SCALE ACCUM &OPTIONAL SHAPE)`

  > Endeavour 206.  Records NAME as a microfloat block, which is what (to-float w i), (~ w i), (accum T),  >    (base T) and (scale T) dispatch on.  >    Endeavour 208: SHAPE, the block size in elements, is recorded as :shape (the block-scaled  >    tcgen05 kinds dispatch on it).


---
### DEFUN `MICROFLOAT-BLOCK-P`
- **Args**: `(TYPE)`

  > Endeavour 206.  The block's plist when TYPE names a microfloat block, else NIL.


---
### DEFPARAMETER `*MICROFLOAT-FORMATS*`

  > Endeavour 206.  The microfloat formats.  :max is the largest finite value, and NIL means the format  >    cannot hold block elements (E8M0 has no zero and no sign, so it is a scale only).


---
### DEFUN `%MF-FORMAT-TYPE-P`
- **Args**: `(TYPE)`

  > Endeavour 206.  T when TYPE is a microfloat format, such as fp4.


---
### DEFUN `%MF-DECODE-BODY`
- **Args**: `(FMT)`

  > Endeavour 206.  Crisp source decoding the code U (an int) in format FMT to a float.  Exact: every  >    step is an integer shift or a multiply by a power of two.


---
### DEFUN `%MF-FP8-ENCODE-BODY`
- **Args**: `(OP FIRST-THRESHOLD STEPS MANTISSA-BITS SHIFT-UP DENORM-SCALE
              SIGN-BIT TOP-CODE MAX-TEXT EXTRA-CLAUSE NAN-CODE)`

  > Endeavour 206.  Crisp source encoding the float X in an E?M? format, by OP (round or ceil).  It finds  >    the exponent E, scales the magnitude by an exact power of two, and adds the rounded mantissa to E's  >    code, so a mantissa that rounds up carries into the exponent by itself.  NaN is tested with (= a a)  >    because (!= a a) is false in Crisp (BUG 153).


---
### DEFUN `%MF-ENCODE-BODY`
- **Args**: `(FMT OP DECODE-NAME)`

  > Endeavour 206.  Crisp source encoding the float X in format FMT.  OP is round for a code, and ceil  >    for a scale, which must not fall below the block's largest element.  Saturates, and NaN encodes as  >    the format's NaN, or as zero where there is none.


---
### DEFUN `%MF-FAKE-QUANT-FORM`
- **Args**: `(NM N X Y)`

  > Endeavour 206.  The expansion of (fake-quant-NAME x y): each element through the block's format,  >    and straight through going backward.  A macro, not a grid function, because the autodiff pass cannot  >    differentiate a stride inside a grid function (BUG 154).


---
### DEFUN `%EXPAND-FAKE-QUANT-FORMS`
- **Args**: `(FORM)`

  > Endeavour 206.  FORM with every (fake-quant-NAME x y) expanded.  The expansion holds a stride, and  >    a stride has to be seen by %expand-stride-macros-in-form, as with reduce-vec.


---
### DEFMACRO `DEF-MICROFLOAT-BLOCK`
- **Args**: `(NAME &KEY BASE SCALE ACCUM SHAPE)`

  > Defines the block-scaled type NAME: a record over two handles, packed codes and one scale per block.  >    real = scale * decode(code).  >    Syntax: (def-microfloat-block mf-w :base fp4 :scale fp8-e4m3 :accum float :shape (16))  >    Defines the handle types NAME-CODES, NAME-SCALES and NAME-FLOATS, make-NAME, quantize-to-NAME,  >    dequantize-from-NAME and fake-quant-NAME.  (to-float w i) and (~ w i) work on a NAME, and (accum T),  >    (base T) and (scale T) name its types.  >    Requirements:  >    - :base is fp4, fp8-e4m3 or fp8-e5m2.  :scale is any microfloat format.  :accum is float.  >    - :shape is one positive size in elements, and even for fp4, whose codes share bytes.  >    Every handle holds whole blocks.  fp4 packs the even element in the low nibble.  A scale rounds up,  >    so the block's largest element always fits.  Each generated function is ordinary Crisp.


---
### DEFMACRO `MAKE-SCRATCH-SOA-VECTOR`
- **Args**: `(STRUCT-TYPE N &KEY (ADDRESS-SPACE LOCAL))`

  > Endeavour 222: a scratch soa-vector of N elements of the def-struct STRUCT-TYPE, workgroup  >    :local by default (:global allowed, as for make-scratch-vector).  It is :compact: offset 0,  >    start 0, pitch = length = N, stride 1.  Its storage is an implicit scratch buffer of  >    footprint(N) bytes, 8-byte aligned.  N must be a compile-time integer.


---
### DEFUN `%225-ASSEMBLE-PRIMAL-REPLAY-CORE`
- **Args**: `(BINDINGS STMTS BODY)`

  > BUG 100's %ad-assemble-primal-replay, with one change (endeavour 225): the statements keyed to ONE  >    binding are a GROUP, all emitted right after it -- a tile fill is several statements in a row,  >    and the original looked each later one up among the bindings AFTER the split, found nothing and  >    dropped it.  One statement per binding gives exactly the original shape:  >        (let (b1 .. bK) STMT .. (let (..rest..) BODY))


---
## File: `C:\Users\cperk\Documents\crisp-man\src\main.lisp`

### DEFUN `PRINT-COMPILER-ERROR`
- **Args**: `(C FILENAME)`

  > Prints a formatted compiler error to *error-output*.  >   >    Endeavour 164: *PRINT-RIGHT-MARGIN* is widened for the whole report.  A source location is a  >    list of path indices, and the pretty printer breaks a long one across ONE LINE PER ELEMENT —  >    a 27-deep location became 27 lines, twice (the condition's own report carries a location too),  >    burying the actual message in a column of digits.  >   >    The margin, NOT *print-pretty*.  Binding *print-pretty* to NIL also switches off the printer's  >    ABBREVIATIONS, so `#'+` comes out as `(FUNCTION +)` — which changed a diagnostic's text and  >    broke 033/errors/08-illegal-function-descendant, whose CHECK-FAIL expects `#'+`.  Widening the  >    margin stops the wrapping and leaves every message character-for-character as it was.


---
### DEFUN `INITIALIZE-DEBUG-CONTEXT`
- **Args**: `(MODULE DI-BUILDER FILEPATH)`

  > Creates and returns the top-level DICompileUnit for a file.


---
### DEFUN `%FLAG-VALUE`
- **Args**: `(FLAGS PREFIX)`

  > The text after PREFIX (e.g. "--log-level=") of the first of FLAGS that starts with it, or NIL.


---
### DEFUN `%PARSE-CHOICE-FLAG`
- **Args**: `(VALUE CHOICES DEFAULT LABEL EXPECTED)`

  > VALUE (a flag's text, or NIL when the flag is absent) mapped through CHOICES, an alist of  >    ("text" . keyword) compared case-insensitively.  NIL gives DEFAULT; anything else is an error  >    naming LABEL and the EXPECTED spellings, and exits.


---
### DEFUN `%PARSE-IR-TARGET`
- **Args**: `(VALUE)`

  > An --ir-target= value as a backend keyword (spv / spirv -> :SPIRV, ptx -> :PTX, else its keyword).


---
### DEFUN `%PARSE-HOIST-TARGET`
- **Args**: `(VALUE)`

  > A --hoist= value as a hoister keyword (l0 / levelzero -> :L0, opencl / cl -> :OPENCL, cuda -> :CUDA).


---
### DEFUN `%RECONCILE-HOIST-TARGET`
- **Args**: `(TARGETS HOIST-NAME TARGET-NAME TARGET-KW)`

  > A hoister needs one IR target.  With no --ir-target at all, enable TARGET-KW and say so; with targets  >    that do not include it, it is an error.  Returns the (possibly defaulted) TARGETS.


---
### DEFUN `PARSE-CLI-ARGS`
- **Args**: `(ARGS)`

  > Parses command-line arguments and returns (values files output-file debug-p single-pass-p targets metadata-p hoist-targets).  > Supports one or more .crisp source files: the last file is treated as the primary (determines output name).


---
### DEFVAR `*HOISTER-EXTRA-ARGS*`

  > Endeavour 190: extra arguments for the hoister -- the --hoist-kernel=source request, the source  >    files to embed and the flags to compile them with (see %hoist-kernel-source-args).


---
### DEFPARAMETER `+API-UNFORWARDED-FLAG-PREFIXES+`

  > Flags a --hoist-kernel=source launcher does NOT pass to the compile API: they are about this  >    invocation's outputs, and the API refuses them (src/api.lisp +api-rejected-flag-prefixes+).


---
### DEFUN `%HOIST-KERNEL-SOURCE-ARGS`
- **Args**: `(ARGS)`

  > Endeavour 190: the hoister arguments for `--hoist-kernel=source` -- one --kernel-source=<path> per  >    .crisp source and one --kernel-flag=<flag> per flag the generated launcher must hand the compile  >    API, so the kernel it compiles at run time is the one hoisted now.


---
### DEFUN `GET-HOISTER-BINARY-PATH`
- **Args**: `(HOIST-ID)`

  > Returns path to crisp-hoist-{id}.exe on Windows or crisp-hoist-{id} on Unix, in the bin/ under  >    crisp-install-root (beside the running crisp-compile; the current directory in a dev session).


---
### DEFUN `INVOKE-HOISTER`
- **Args**: `(HOIST-ID METACRISP-FILE)`

  > Invokes crisp-hoist-{id}.exe with the given .metacrisp file


---
### DEFUN `%LINK-BITCODE-FILE`
- **Args**: `(MODULE PATH)`

  > Parse the bitcode file PATH and link it into MODULE so that linking a library changes the  >    module only by the functions its kernels CALL:  >      * every function the library defined gets internal linkage -- what clang's  >        -mlink-builtin-bitcode does -- so opt -O3 inlines what is called (BUG 089: otherwise every  >        libdevice function reached the PTX, and one never called made the module unloadable);  >      * every function the link added that nothing uses is deleted at once (repeatedly: library  >        functions call each other), so later passes -- %ptx-finalize-libdevice's 'uses libdevice'  >        test, the nvvm-reflect-ftz flag -- see only what is used;  >      * the module keeps its OWN data layout (Crisp's modules have none; libdevice's would change  >        how -O3 optimizes the kernels).  >    Kernels and Crisp's own functions are defined before the link and are never touched.  >    Returns NIL, or a message saying what failed (callers decide: the CLI quits, the API reports).


---
### DEFUN `LINK-FOREIGN-BITCODE`
- **Args**: `(MODULE BC-FILES)`

  > Endeavor 122 (FFI): link each .bc in BC-FILES into MODULE (%link-bitcode-file: its definitions  >    become internal) so def-foreign-function calls and libdevice transcendentals resolve at compile  >    time.  Quits with a clear error when a file is missing or cannot be read, parsed or linked.


---
### DEFUN `%OUTPUT-BASE-NAME`
- **Args**: `(FILEPATH)`

  > The name every output of FILEPATH is written under: its own name, or <name>_grad under --differentiate.


---
### DEFUN `%READ-CRISP-FORMS`
- **Args**: `(FILES)`

  > Every top-level form of FILES, in order, read in :crisp-language.  >    Endeavour 193: records each list's file and line (*193-form-sites*) for the die report.


---
### DEFUN `%COMPILE-FILES-SINGLE-PASS`
- **Args**: `(FILES MODULE BUILDER DI-BUILDER DI-COMPILE-UNIT)`

  > --single-pass: compile each file's forms as they are read, with one shared toplevel index so that  >    location indices are unique across the entire compilation unit.  >    Endeavour 193: records each list's file and line (*193-form-sites*) for the die report.


---
### DEFUN `%EMIT-TARGET-OUTPUT`
- **Args**: `(TARGET-BACKEND MODULE FILEPATH DEBUG-P)`

  > Writes MODULE for TARGET-BACKEND next to FILEPATH -- .spv, .ptx or .ll -- and returns (KIND PATH);  >    the generic backend prints the IR to stdout and returns NIL.


---
### DEFUN `%GENERATE-FILE-METADATA`
- **Args**: `(FILEPATH GENERATED-OUTPUTS CAPTURED-FORMS)`

  > Writes FILEPATH's .metacrisp (once, after every target's output exists) and returns the list of  >    metacrisp files written -- the hoisters' inputs.


---
### DEFUN `%RUN-HOISTERS`
- **Args**: `(HOIST-TARGETS METACRISP-FILES)`

  > Invokes each requested hoister on each metacrisp file that exists.


---
### DEFUN `COMPILE-FILES`
- **Args**: `(FILES OUTPUT-FILE DEBUG-P SINGLE-PASS-P TARGETS METADATA-P
              HOIST-TARGETS &OPTIONAL BC-FILES)`

  > Compiles the given files as a single unit (in order), iterating over requested targets, then invokes hoisters.  > When multiple files are given, forms are read from each file in order and compiled together as if they  > had been one file.  The LAST file is the primary: its name determines output file names and the debug  > compile-unit filepath.


---
### DEFUN `%EXPAND-LINK-BITCODE-FLAGS`
- **Args**: `(ARGS)`

  > ARGS with each --link-bitcode=PATH replaced by PATH: the flag is another spelling of a positional  >    .bc library (the compile API's only spelling), so every rule about .bc arguments applies to both.  >    Quits when PATH is empty or not a .bc file.


---
### DEFUN `MAIN`

  > Main entry point for the crisp-compile executable.  `crisp-compile --serve` runs the compile  >    server instead (endeavour 190; serve-main, in src/api.lisp).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\mangling.lisp`

### DEFVAR `*TEMPLATE-ARITY-LOOKUP-FN*`

  > A hook for looking up the arity of a template by name (symbol or string).  >    Should be set by the templates module. Returns integer or nil.


---
### DEFUN `SPLIT-STRING`
- **Args**: `(STRING DELIMITER)`

  > Splits a string by a character delimiter.


---
### DEFVAR `*186-MANGLED-NAME-TOKENS*`

  > BUG 186.  Mangled template-instance NAME (string) -> its token strings, base first, as  >    mangle-template-struct-name built it.  A param that is a registered type (a def-struct such as  >    MY_PT or the 101 shadow struct SAMPLE_ADJ) is ONE token even when its name contains #\_.  >    Never cleared: a mangled name's tokens do not depend on the compile that produced it.


---
### DEFUN `%186-PARAM-TOKENS`
- **Args**: `(MANGLED-PARAM)`

  > BUG 186.  The token strings one already-mangled template param contributes to its parent's name.  >    In order: a recorded mangled name -> its recorded tokens (so POINT_FLOAT still regroups to  >    (POINT FLOAT) by arity); a registered type name (def-struct, alias) -> one whole token, even with  >    #\_ in it; anything else -> the old split on #\_ (today's behaviour).


---
### DEFUN `MANGLE-TEMPLATE-STRUCT-NAME`
- **Args**: `(NAME PARAMS)`

  > Generates the mangled name for a struct template instance. e.g. POINT (FLOAT) -> POINT_FLOAT  >    BUG 186: also records the name's tokens in *186-mangled-name-tokens*, so the unmangler need not  >    guess where a param with #\_ in its name (MY_PT, SAMPLE_ADJ) begins and ends.


---
### DEFUN `%UNMANGLED-SYMBOL`
- **Args**: `(TOKEN-STR PACKAGE)`

  > The symbol a mangled template-name token stands for.  Prefers a type the user registered in  >    :crisp-language over a same-named symbol in PACKAGE: a template such as CELL lives in  >    crisp.compiler, so interning there minted CRISP.COMPILER::Q-C, which *crisp-types* has never heard  >    of, and (+ (~ a) (~ b)) died with "Cannot operate on Q-C and Q-C" (endeavour 202).  A symbol  >    PACKAGE already has registered wins, which keeps the shadowed primitives (CHAR, FLOAT) as they were.


---
### DEFUN `RECONSTRUCT-ONE-ARG`
- **Args**: `(TOKENS PACKAGE)`

  > Reads exactly one logical form (atom or template-expr) from tokens.


---
### DEFUN `RECONSTRUCT-N-ARGS`
- **Args**: `(TOKENS N PACKAGE)`

  > Consumes N arguments from tokens.


---
### DEFUN `RECONSTRUCT-TEMPLATE-ARGS`
- **Args**: `(TOKENS PACKAGE)`

  > Recursively groups tokens into lists based on template arity.  >    tokens: list of strings.  >    package: the fallback package for interning.  >    Returns: (values property-list remaining-tokens)  >    FIX: numeric token strings are parsed as integers before interning as symbols.


---
### DEFUN `UNMANGLE-TEMPLATE-STRUCT-NAME`
- **Args**: `(SYMBOL)`

  > Attempts to reverse mangling for known parameterized types like CELL.  >    Returns the list form (e.g. (CELL FLOAT :GLOBAL :READ-WRITE)) or NIL.  >    Returns NIL immediately for uninterned symbols (gensyms produced by  >    brand instance differentiation) since they cannot be mangled struct names.  >    BUG 186: the tokens come from *186-mangled-name-tokens* when mangle-template-struct-name  >    recorded the name; otherwise from splitting on every #\_ (the old way).


---
### DEFUN `MANGLE-PARAM-TYPE-NAME`
- **Args**: `(TYPE)`

  > Helper to mangle a type specifier for function names.


---
### DEFUN `MANGLE-FUNCTION-VARIANT-NAME`
- **Args**: `(BASE-NAME PARAM-TYPES)`

---
### DEFUN `MANGLE-TYPE-SPEC`
- **Args**: `(TYPE-SPEC)`

  > Creates a string representation of a type spec for name mangling.  >    Extended to handle integers (e.g. tensor arity N in canonical list form).


---
### DEFUN `%LAZY-VARIANT-NAME`
- **Args**: `(BASE-NAME ACTIVE-ENV)`

  > BUG 090 (b).  The mangled name of a lazily instantiated &optional / &key variant.  >    mangle-function-variant-name joins only the parameter TYPES, and bind-keyword-args represents  >    each supplied keyword as a placeholder parameter of type KEYWORD followed by its value -- so  >    (scale b :by 3) and (scale c :plus 5) both became SCALE_int_keyword_int, and the second call  >    would run the first call's variant.  Here each KEYWORD placeholder is replaced by the NAME of the  >    key it introduces (the parameter that follows it): SCALE_int_key-by_int vs SCALE_int_key-plus_int.  >    Keys are named in CALL order, so (:by 1 :plus 2) and (:plus 2 :by 1) are separate, both correct,  >    variants.  Non-keyword parameters mangle exactly as before.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\metadata-val.lisp`

### DEFMACRO `DEFINE-FORWARD-ONLY-VALIDATOR`
- **Args**: `(NAME ARGS &BODY BODY)`

  > Like defun, but the resulting function returns T trivially when  >    *differentiate-p* is set.  Use for metadata validators that describe  >    forward-kernel structure — under --differentiate the metacrisp describes  >    the backward kernel with a different shape, so the forward-only check  >    doesn't apply.


---
### DEFUN `VALIDATE-KERNEL-METADATA`
- **Args**: `(METADATA-PATH KERNEL-NAME &KEY (TARGETS NIL TARGETS-P))`

---
### DEFUN `VALIDATE-10-BASICS-META`
- **Args**: `(PATH)`

---
### DEFUN `VALIDATE-10-BASICS-SPV`
- **Args**: `(PATH)`

---
### DEFUN `VALIDATE-10-BASICS-MULTI`
- **Args**: `(PATH)`

---
### DEFUN `VALIDATE-12-MULTIPLE-KERNELS`
- **Args**: `(PATHS)`

  > Validates that multiple kernel metadata files are generated.


---
### DEFUN `VALIDATE-DEF-RECORD-EXPLOSION`
- **Args**: `(METADATA-PATH)`

  > Validates that def-record types are exploded in physical signatures.


---
### DEFUN `VALIDATE-SCRATCH-CELL-EXPLOSION`
- **Args**: `(METADATA-PATH)`

  > Validates that scratch cells explode to 3 slots in metadata.


---
### DEFUN `VALIDATE-MULTIPLE-SCRATCH-CELLS`
- **Args**: `(METADATA-PATH)`

  > Validates that metadata contains 2 distinct implicit scratch cell parameters.


---
### DEFUN `VALIDATE-DEF-RECORD-EXPLOSION-IR`
- **Args**: `(IR-PATH)`

  > Validates that def-record types are exploded in LLVM IR signatures.  >    Takes a path to a .ll file containing LLVM IR.


---
### DEFUN `VALIDATE-SCRATCH-CELL-EXPLOSION-IR`
- **Args**: `(IR-PATH)`

  > Validates that scratch cells explode to 3 LLVM parameters in IR signatures.  >    Checks for: ptr addrspace(N), i64 (size), i64 (offset).  >      >    Example expected signature:  >    define i32 @kernel_cell_int_global_read_write_int(ptr addrspace(1) %0, i64 %1, i64 %2, i32 %3)  >    where %0, %1, %2 are the exploded cell (ptr, size, offset) and %3 is the explicit int param.


---
### DEFUN `VALIDATE-TOP-KERNEL-4-ARGS-IR`
- **Args**: `(IR-PATH)`

  > Validates that top_kernel has exactly 4 parameters (3 from cell + 1 int).


---
### DEFUN `VALIDATE-DEF-RECORD-EXPLODE-IR`
- **Args**: `(IR-PATH)`

  > Validates that v-point def-record explodes to 2 i32 parameters.


---
### DEFUN `VALIDATE-MY-KERNEL-SCRATCH-IR`
- **Args**: `(IR-PATH)`

  > Validates that my_kernel has implicit scratch cell parameters.


---
### DEFUN `VALIDATE-KERNEL-NAME-EXACT-IR`
- **Args**: `(IR-PATH EXPECTED-NAME)`

  > Validates that kernel has exact name (case-sensitive).


---
### DEFUN `VALIDATE-C-STYLE-NAME-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-CALL-FUNCTION-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-CALL-FUNCTION-F-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-RETURN-7-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-CELL-ADD-I-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-CELL-ADD-F-IR`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-NO-SUBST-OVERLOADS`
- **Args**: `(IR-PATH)`

  > Validates that both distance_point_point and distance_coordinate_coordinate  >    are defined and called in the IR. Used for :subst :no tests where explicit  >    as-point/as-coordinate casts are required.


---
### DEFUN `COUNT-SUBSTRING`
- **Args**: `(NEEDLE HAYSTACK)`

  > Count occurrences of NEEDLE in HAYSTACK. Returns integer count.


---
### DEFUN `%EXTRACT-FN-BODY-FROM-IR`
- **Args**: `(IR-CONTENT FN-DEFINE-PREFIX)`

  > Returns the substring of IR-CONTENT covering the body of a function  >    whose `define` line starts with FN-DEFINE-PREFIX (e.g.  >    "define void @measure_distance(").  The body spans from the  >    `define` line through the matching closing `}` at column 0.  >    Returns NIL if no such function found.  >   >    In LLVM IR the function-closing brace is the only `}` that appears at  >    column 0; nested braces (e.g. struct literals) are indented.


---
### DEFUN `VALIDATE-DESCENDANT-DISTANCE`
- **Args**: `(IR-PATH)`

  > Validates descendant substitution: coordinate can substitute for point.  >    Expected: distance_point_point called 2x, distance_coordinate_coordinate called 1x  >    in the FORWARD kernel body (measure_distance).  The check is scoped to  >    the forward kernel so it stays meaningful under --differentiate, where  >    the backward kernel recomputes forward values for chain-rule purposes.


---
### DEFUN `VALIDATE-ANCESTOR-DISTANCE`
- **Args**: `(IR-PATH)`

  > Validates ancestor substitution: point can substitute for coordinate.  >    Expected: distance_coordinate_coordinate called 2x, distance_point_point called 1x  >    in the FORWARD kernel body (measure_distance).  Scoped to the forward  >    kernel for the same reason as validate-descendant-distance.


---
### DEFUN `VALIDATE-DERIVED-ACCESSORS`
- **Args**: `(IR-PATH)`

  > Validates that all five x~ accessor overloads are defined and called:  >    x__point, x__dot, x__conclusion, x__pair, x__coordinate.


---
### DEFUN `VALIDATE-GENERIC-GRAD-SIGNATURE`
- **Args**: `(IR-PATH FORWARD-NAME EXPECTED-COMMAS)`

---
### DEFUN `VALIDATE-BASIC-GRAD-SIGNATURE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-POINT-IN-METADATA`
- **Args**: `(METADATA-PATH)`

  > Validates that the base struct 'point' appears in metadata when a derived  >    type is used on a kernel boundary. Also verifies derived type names like  >    'coordinate', 'dot', 'conclusion' are NOT listed as separate structs.


---
### DEFUN `VALIDATE-ADDITION-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-MULTIPLY-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-SUBTRACTION-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-DIVISION-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-TRANSCENDENTAL-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-NESTED-CHAIN-RULE`
- **Args**: `(IR-PATH)`

---
### DEFUN `VALIDATE-INTEGER-LITERALS-IR`
- **Args**: `(IR-PATH)`

  > Validates that integer literal suffixes produce the correct LLVM integer types.  >    Expects:  ret-uchar->i8, ret-char->i8, ret-short/ret-ushort->i16,  >              ret-uint->i32, ret-long/ret-ulong->i64.


---
### DEFUN `VALIDATE-FLOAT-LITERALS-IR`
- **Args**: `(IR-PATH)`

  > Validates that float literal suffixes produce the correct LLVM float types.  >    Expects: ret-half->half, ret-float->float, ret-bfloat16->bfloat, ret-double->double.


---
### DEFUN `%READ-METACRISP-FORMS`
- **Args**: `(PATH)`

  > Reads all top-level forms from a .metacrisp file. Returns NIL if file missing.


---
### DEFUN `%METACRISP-SECTION`
- **Args**: `(FORMS KEY)`

  > Returns the cdr of the first top-level form whose car is KEY.


---
### DEFUN `%METACRISP-FIND-KERNEL`
- **Args**: `(FORMS KERNEL-NAME)`

  > Returns the plist for the named kernel, or NIL.


---
### DEFUN `%FIND-RECORD-DEF`
- **Args**: `(RECORDS-SECTION NAME)`

  > Finds (def-record NAME ...) in a list of forms. Returns the form or NIL.


---
### DEFUN `%RECORD-MEMBER-COUNT`
- **Args**: `(REC-FORM)`

  > Counts the members listed in a (def-record NAME member...) form.


---
### DEFUN `%FIND-DECL-ENTRY`
- **Args**: `(DECL-SIG NAME)`

  > Finds the declared-signature entry whose :name matches (case-insensitive).


---
### DEFUN `%USER-RECORD-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC refers to a user-defined def-record (not a storage handle or primitive).  >    Handles both bare symbols and list forms like (v-point :earnestness 3.0).


---
### DEFUN `%PHYSICAL-ARRAY-SPLIT`
- **Args**: `(TYPE-SPEC)`

  > When TYPE-SPEC (or the def-type alias it names) is (ARRAY ELEM N) with an integer N, returns  >    (VALUES ELEM N); otherwise NIL.  Used by %enumerate-physical-types to split a record's array  >    member into one physical slot per element, as codegen does.


---
### DEFUN `%ENUMERATE-PHYSICAL-TYPES`
- **Args**: `(TYPE-SPEC)`

  > Returns a flat list of primitive Crisp type-specs for TYPE-SPEC.  >    Records are recursively flattened to their runtime members (excluding :c-t members).  >    List forms like (v-point :earnestness 3.0) use the base record type.  >    Brand-typed members are resolved to their base types.  >    BUG 133 (endeavour 190): an (ARRAY ELEM N) -- a record's array member -- is N copies of ELEM's  >    own flattening, because codegen passes each element as its own kernel parameter.


---
### DEFUN `VALIDATE-REC-KB-NON-OVERLOADABLE`
- **Args**: `(IR-PATH)`

  > Validates backward kernel for 01-non-overloadable-accessor.  >    Expects: (VP_X VP_Y C C_GRAD &out VP_X_GRAD VP_Y_GRAD) = 14 params = 13 commas.


---
### DEFUN `VALIDATE-REC-KB-BASIC`
- **Args**: `(IR-PATH)`

  > Validates backward kernel for 03-basic-rec-at-kb.  >    Same signature shape as non-overloadable: 14 params = 13 commas.


---
### DEFUN `VALIDATE-REC-KB-NOT-FLOAT`
- **Args**: `(IR-PATH)`

  > Validates backward kernel for 05-not-float.  >    Post 101 endeavor: integer fields are also differentiable (with float-typed  >    _GRAD slots).  x (int) and y (float) both get gradient outputs.  >    Expects: (VP_X VP_Y C C_GRAD &out VP_X_GRAD VP_Y_GRAD) = 14 params = 13 commas.


---
### DEFUN `VALIDATE-REC-KB-UNUSED-FIELD`
- **Args**: `(IR-PATH)`

  > Validates backward kernel for 07-unused-field.  >    Both fields are float, even though x is unused in the body (its grad is 0).  >    Expects: (VP_X VP_Y C C_GRAD &out VP_X_GRAD VP_Y_GRAD) = 14 params = 13 commas.


---
### DEFUN `VALIDATE-REC-KB-CT-PROP`
- **Args**: `(IR-PATH)`

  > Validates backward kernel for 09-compile-time-prop.  >    Two v-point inputs (c-t :earnestness excluded), each with 2 float fields.  >    Expects: (VP-1_X VP-1_Y VP-2_X VP-2_Y C C_GRAD &out VP-1_X_GRAD VP-1_Y_GRAD VP-2_X_GRAD VP-2_Y_GRAD)  >    = 22 params = 21 commas.


---
### DEFUN `VALIDATE-MULTIPLY-GRAD-METADATA`
- **Args**: `(PATHS)`

  > Validates the backward grad metacrisp for 01-multiply.  >    Checks: kernel name, physical sig (18 params), declared sig (6 params with  >    correct names and directions), and source path present.


---
### DEFUN `VALIDATE-RECORD-GRAD-METADATA`
- **Args**: `(PATHS)`

  > Validates the backward grad metacrisp for 03-record-at-boundary.  >    Checks: kernel name, physical sig (14 params), declared sig (6 params with  >    correct names and directions), and source path present.


---
### DEFUN `%FIND-STRUCT-DEF`
- **Args**: `(STRUCTS-SECTION NAME)`

  > Finds (def-struct NAME ...) in a list of forms from a :structs section.  > Returns the form or NIL.


---
### DEFUN `%071-KERNEL-BODY`
- **Args**: `(IR FUNCTION-NAME)`

  > Extracts the body of the named LLVM kernel function from IR string.  >    Searches for 'define ... @function-name' using a prefix match so that  >    mangled names like compact_mat_get_tensor_float_2_... are found by  >    searching for '@compact_mat_get'.  >    Returns the function body substring, or NIL if not found.


---
### DEFUN `%071-HAS-STRIDE-MUL`
- **Args**: `(BODY)`

  > Returns T if BODY contains a stride multiply: a 'mul i64' instruction  >    whose second operand is a register (not a ptrtoint sizeof constant).  >    Byte-offset multiplies (mul i64 %reg, ptrtoint(...)) are excluded.


---
### DEFUN `VALIDATE-071-01-COMPACT-VECTOR-GET-IR`
- **Args**: `(IR-PATH)`

  > Validates compact vector GET IR: no stride multiply, no offset load.  >    Checks:  >      - No 'mul i64 %reg, %reg' (stride multiply) in the kernel body.  >      - No load from offset field (field index 1)  — :compact skips offsets entirely.


---
### DEFUN `VALIDATE-071-02-COMPACT-VECTOR-SET-IR`
- **Args**: `(IR-PATH)`

  > Validates compact vector SET IR: no stride multiply, no offset load.  >    Checks:  >      - No 'mul i64 %reg, %reg' (stride multiply) in the kernel body.  >      - No load from offset field — :compact skips offsets entirely.


---
### DEFUN `VALIDATE-071-03-COMPACT-MATRIX-GET-IR`
- **Args**: `(IR-PATH)`

  > Validates compact matrix GET IR: exactly one mul i64 (Horner), no stride load.  >    Checks:  >      - Exactly one 'mul i64' in the kernel body  (i_0 * ext[1])  >      - No load from the strides array field (struct field index 2)


---
### DEFUN `VALIDATE-071-05-STRIDED-VECTOR-IR`
- **Args**: `(IR-PATH)`

  > Validates strided vector GET IR: stride multiply must be present.  >    Checks:  >      - A 'mul i64 %reg, %reg' (stride multiply) IS present in the kernel body.  >        This confirms the compact optimization is NOT applied to :strided tensors.


---
### DEFUN `%072-HAS-OFFSET-LOAD`
- **Args**: `(BODY)`

  > Returns T if BODY contains a load from the tensor offset field (struct field index 1).  >    The GEP pattern is 'i32 0, i32 1' (field 0=parent, 1=offsets, 2=strides, 3=extents).


---
### DEFUN `VALIDATE-072-01-COMPACT-OFFSET-VECTOR-GET-IR`
- **Args**: `(IR-PATH)`

  > Validates :compact-offset vector GET IR:  >      - No stride mul (compact strides)  >      - Offset field IS loaded (non-zero offset supported)  >      - add i64 present


---
### DEFUN `VALIDATE-072-02-COMPACT-OFFSET-VECTOR-SET-IR`
- **Args**: `(IR-PATH)`

  > Validates :compact-offset vector SET IR:  >      - No stride mul  >      - Offset field IS loaded


---
### DEFUN `VALIDATE-072-04-COMPACT-NO-OFFSET-IR`
- **Args**: `(IR-PATH)`

  > Validates :compact vector GET IR (strengthened regression):  >      - No stride mul  >      - No offset field load  ← new check vs 071


---
### DEFUN `%074-COUNT-KERNEL-PARAMS`
- **Args**: `(IR KERNEL-NAME)`

  > Returns the parameter count of the named kernel from the IR string,  >    or NIL if the kernel is not found.  >    Handles nested parens in type names like addrspace(3) by counting  >    only top-level commas.


---
### DEFUN `VALIDATE-074-02-SCRATCH-VECTOR-PROPAGATION-IR`
- **Args**: `(IR-PATH)`

  > Validates scratch vector propagation IR (updated for 6-tuple tensor names, no access).


---
### DEFUN `VALIDATE-074-03-SCRATCH-TENSOR-PROPAGATION-IR`
- **Args**: `(IR-PATH)`

  > Validates scratch tensor (N=3) propagation IR (updated for 6-tuple tensor names, no access).


---
### DEFUN `VALIDATE-074-04-SCRATCH-MATRIX-PROPAGATION-IR`
- **Args**: `(IR-PATH)`

  > Validates scratch matrix (N=2) propagation IR (updated for 6-tuple tensor names, no access).


---
### DEFUN `%075-FIND-KERNEL`
- **Args**: `(METACRISP-PATH KERNEL-NAME)`

  > Reads a metacrisp file and returns the plist for the named kernel, or NIL.


---
### DEFUN `%075-VALIDATE-TENSOR-IMPLICIT`
- **Args**: `(TAG K-DEF EXPECTED-TYPE-HEAD EXPECTED-N EXPECTED-SLOTS
              EXPECTED-ADDR-SPACE EXPECTED-SIZE-EXPR)`

  > Shared checker for 075-0x validators.  >    Verifies:  >      - exactly one implicit param  >      - :type is a cons whose first element is TENSOR with the correct N and :address-space  >      - :size-expr is present and equals EXPECTED-SIZE-EXPR  >      - :range spans exactly EXPECTED-SLOTS physical slots starting at 0  >      - :physical-signature has EXPECTED-SLOTS entries for the implicit range,  >        first entry (C-POINTER ...), remaining entries ULONG


---
### DEFUN `VALIDATE-075-01-SCRATCH-VECTOR-IMPLICIT-META`
- **Args**: `(META-PATH)`

  > Validates scratch vector (N=1) metacrisp:  >      - implicit :type is (TENSOR INT 1 :ADDRESS-SPACE :LOCAL ...) canonical list  >      - physical-signature has 6 exploded scalar entries for the implicit range  >      - :range is (0 5)


---
### DEFUN `VALIDATE-075-02-SCRATCH-TENSOR-N3-IMPLICIT-META`
- **Args**: `(META-PATH)`

  > Validates scratch tensor (N=3) metacrisp:  >      - implicit :type is (TENSOR FLOAT 3 :ADDRESS-SPACE :LOCAL ...) canonical list  >      - physical-signature has 12 exploded scalar entries for the implicit range  >      - :range is (0 11)


---
### DEFUN `VALIDATE-075-03-SCRATCH-MATRIX-IMPLICIT-META`
- **Args**: `(META-PATH)`

  > Validates scratch matrix (N=2) metacrisp:  >      - implicit :type is (TENSOR FLOAT 2 :ADDRESS-SPACE :LOCAL ...) canonical list  >      - physical-signature has 9 exploded scalar entries for the implicit range  >      - :range is (0 8)


---
### DEFUN `VALIDATE-VEC-ADD-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 01-vec-add (vector addition):  >      - @vec_add_grad is defined  >      - TENSOR_FLOAT_1_GLOBAL_COMPACT type present (gradient tensors, no access in name)  >      - fadd instruction present (addition backward)  >      - idx_GRAD is NOT present (integer scalar filtering)


---
### DEFUN `VALIDATE-VEC-MULTIPLY-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 02-vec-multiply (vector product rule):  >      - @vec_mult_grad is defined  >      - fmul instruction present  >      - TENSOR_FLOAT_1_GLOBAL_COMPACT type present (no access in name)  >      - idx_GRAD is NOT present


---
### DEFUN `VALIDATE-VEC-MIXED-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 03-vec-mixed (scalar float + tensor inputs):  >      - @vec_scale_grad is defined  >      - %scale_grad present  >      - TENSOR_FLOAT_1_GLOBAL_COMPACT present (no access in name)  >      - fmul present  >      - idx_GRAD is NOT present


---
### DEFUN `VALIDATE-MATRIX-ADD-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 04-matrix-add (2D matrix, two indices):  >      - @mat_add_grad is defined  >      - TENSOR_FLOAT_2_GLOBAL_COMPACT type present (no access in name)  >      - fadd present  >      - row_GRAD and col_GRAD are NOT present (integer scalar filtering)


---
### DEFUN `VALIDATE-TENSOR-ADD-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 05-tensor-add (3D tensor, three indices):  >      - @tensor_add_grad is defined  >      - TENSOR_FLOAT_3_GLOBAL_COMPACT type present (no access in name)  >      - fadd present  >      - d0_GRAD, d1_GRAD, d2_GRAD are NOT present (integer scalar filtering)


---
### DEFUN `VALIDATE-VEC-TRANSCENDENTAL-GRAD`
- **Args**: `(IR-PATH)`

  > Validates the backward kernel for 06-vec-transcendental (sin with cos chain rule):  >      - @vec_sin_grad is defined  >      - @llvm.cos.f32 intrinsic declared and called (derivative of sin is cos)  >      - fmul present (chain rule: cos(x) * adj)  >      - idx_GRAD is NOT present


---
### DEFUN `VALIDATE-VEC-BASIC-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/01-vec-basic-sub-function:  >      - @some_operation_grad is defined (the _GRAD companion)  >      - @vec_sub_op_grad is defined (the backward kernel)  >      - some_operation_grad is called inside vec_sub_op_grad body  >      - fadd present (gradient accumulation)  >      - idx_GRAD NOT present (integer index filtered)


---
### DEFUN `VALIDATE-VEC-CHAIN-DEPTH-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/02-vec-chain-depth:  >      - three _GRAD companions defined: some_operation_grad, other_operation_grad, final_operation_grad  >      - @vec_chain_grad backward kernel defined  >      - idx_GRAD NOT present


---
### DEFUN `VALIDATE-MAT-BASIC-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/03-matrix-basic-sub-function:  >      - @scale_and_bias_grad defined  >      - @mat_sub_op_grad defined  >      - 2D gradient tensor type present (TENSOR_FLOAT_2 ... READ-WRITE)  >      - fmul present (product rule for a*b)  >      - row_GRAD and col_GRAD NOT present


---
### DEFUN `VALIDATE-TENSOR-BASIC-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/04-tensor-basic-sub-function:  >      - @combine_grad defined  >      - @tensor_sub_op_grad defined  >      - 3D gradient tensor type present  >      - d0_GRAD, d1_GRAD, d2_GRAD NOT present


---
### DEFUN `VALIDATE-VEC-MVB-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/05-vec-multi-value-return:  >      - @split_op_grad defined (two t_grad inputs, two delta outputs)  >      - @vec_mvb_op_grad defined  >      - split_op_grad called in backward kernel body  >      - idx_GRAD NOT present


---
### DEFUN `VALIDATE-VEC-FAN-OUT-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/06-vec-fan-out:  >      - @some_operation_grad and @augmentation_grad both defined  >      - @vec_fan_op_grad defined  >      - both _GRAD functions referenced (two paths contribute to A_GRAD)  >      - idx_GRAD NOT present


---
### DEFUN `VALIDATE-VEC-MIXED-SUB-GRAD`
- **Args**: `(IR-PATH)`

  > Validates 081/07-vec-mixed-scalar-tensor:  >      - @scale_element_grad defined  >      - @vec_scale_sub_grad defined  >      - scalar scale_GRAD present (float scalar gradient)  >      - TENSOR_FLOAT_1 present (tensor gradient for A_GRAD)  >      - fmul present (product rule for s*a)  >      - idx_GRAD NOT present


---
### DEFUN `VALIDATE-ATOMICRMW-ADD`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw add (integer fetch-and-add) is present in the IR.  > Used by: 01-atomic-add-cell, 03-atomic-inc-cell.


---
### DEFUN `VALIDATE-ATOMICRMW-SUB`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw sub (integer fetch-and-sub) is present in the IR.  > Used by: 02-atomic-sub-cell, 04-atomic-dec-cell.


---
### DEFUN `VALIDATE-ATOMICRMW-MIN`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw min (signed integer fetch-and-min) is present in the IR.  > Used by: 05-atomic-min-cell.


---
### DEFUN `VALIDATE-ATOMICRMW-MAX`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw max (signed integer fetch-and-max) is present in the IR.  > Used by: 06-atomic-max-cell.


---
### DEFUN `VALIDATE-ATOMICRMW-XCHG`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw xchg (unconditional exchange) is present in the IR.  > Used by: 07-atomic-xchg-cell, 09-atomic-set-alias.


---
### DEFUN `VALIDATE-ATOMICRMW-FADD`
- **Args**: `(IR-PATH)`

  > Verifies atomicrmw fadd (float fetch-and-add) is present in the IR.  > Used by: 08-atomic-add-float.


---
### DEFUN `VALIDATE-TENSOR-AD-ATOMIC`
- **Args**: `(IR-PATH)`

  > Validates that tensor gradient accumulation in the backward kernel uses atomicrmw fadd.  > Checks:  >   - tensor_ad_atomic_grad function is defined  >   - atomicrmw instruction is present (atomic gradient accumulation)  >   - idx_GRAD is NOT present (integer index is non-differentiable)


---
### DEFUN `%089-FIND-KERNEL`
- **Args**: `(METACRISP-PATH)`

  > Parse metacrisp file and return the first kernel plist.


---
### DEFUN `%089-DECL-STRATEGY=`
- **Args**: `(DECL-VALUE EXPECTED-STRATEGY)`

  > True if the :strategy keyword in DECL-VALUE equals EXPECTED-STRATEGY (string-equal).


---
### DEFUN `%089-CHECK-DISPATCH-KEY`
- **Args**: `(K-DEF KEY EXPECTED-HEAD)`

  > Return the value at KEY in K-DEF, verifying the head symbol name matches EXPECTED-HEAD.


---
### DEFUN `%ENDS-WITH-GRAD-P`
- **Args**: `(NAME)`

  > Returns T if NAME (a string) ends with '_grad' (case-insensitive).


---
### DEFUN `%STRIP-GRAD-SUFFIX`
- **Args**: `(NAME)`

  > Returns NAME with the trailing 5-character '_grad' suffix removed.


---
### DEFUN `VALIDATE-NO-SROA-GRAD-LEAK`
- **Args**: `(METADATA-PATH)`

  > Locks the no-SROA-grad-leak invariant for backward kernels.  >   >    For every entry in the kernel's :declared-signature whose :name ends in  >    '_grad', the name stripped of '_grad' must also appear as an entry's  >    :name in the same declared-signature.  >   >    This catches the failure mode where SROA-expanded scalar components of a  >    compound type (e.g. a tensor's offset/stride/extent/length/parent/byte-size)  >    leak as standalone _grad cells in the backward kernel signature, rather  >    than riding along inside the single logical _grad companion of the  >    compound parameter.  >   >    In the forward (non --differentiate) suite, no _grad entries exist in  >    declared-signature at all, so the validator passes trivially. The same  >    test file therefore locks the invariant under both passes.


---
### DEFUN `VALIDATE-220-HANDLE-TYPES-RESOLVABLE`
- **Args**: `(METADATA-PATH)`

  > Endeavour 220 spec validator.  METADATA-PATH is a .metacrisp path, or a list of them (one per kernel).  >    Every storage-handle parameter (one carrying :address-space) of every kernel must have a :type that a  >    metacrisp reader can resolve: following alias NAMES through the :aliases block must end in a list  >    headed by VECTOR, MATRIX, CELL or TENSOR.  An unexpanded specialization such as (in-vec float :compact)  >    fails -- that is the pre-220 bug.  Also fails if no storage-handle parameter was checked at all.


---
### DEFUN `VALIDATE-222-SOA-PARAM-METADATA`
- **Args**: `(METADATA-PATH)`

  > Endeavour 222 spec validator.  METADATA-PATH is a .metacrisp path, or a list of them.  >    For every kernel parameter whose :type is a soa-vector:  >      - its :range spans 7 slots (PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE);  >      - the physical signature has (c-pointer :address-space AS) at the range start, AS being the  >        parameter's :address-space, then 6 ulongs;  >      - its :align is the :align of its :type.  >    For every kernel: the declared ranges are contiguous and end at the last physical slot.  >    Fails if no soa-vector parameter was checked.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\metadata.lisp`

### DEFUN `%MODULE-USES-CLUSTER-REACH-P`

  > T if anything in this module multicasts a load or declares a :mode :cluster barrier.  >   >    Both tables are populated during analysis and cleared per module, so by serialization time  >    they are a complete record of whether the module's kernels depend on peers.


---
### DEFUN `VALIDATE-METADATA-DEF-TYPE`
- **Args**: `(METADATA-PATH TYPE-NAME TARGET-TYPE)`

---
### DEFUN `VALIDATE-01-ALIASES`
- **Args**: `(METADATA-PATH)`

---
### DEFUN `VALIDATE-STRUCT-PRESENCE`
- **Args**: `(METADATA-PATH EXPECTED-STRUCTS &KEY (UNEXPECTED-STRUCTS NIL))`

---
### DEFUN `VALIDATE-04-BASIC-STRUCT`
- **Args**: `(METADATA-PATH)`

---
### DEFUN `VALIDATE-06-NESTED-STRUCTS`
- **Args**: `(METADATA-PATH)`

---
### DEFPARAMETER `*SOA-VECTOR-PHYSICAL-WIDTH*`

  > Endeavour 222: ABI slots of a soa-vector parameter: PTR, BYTE_SIZE, OFFSET, START, LENGTH,  >    PITCH, STRIDE (the storage parent exploded, then the five ulong fields of the record).


---
### DEFUN `COLLECT-KERNEL-DEPENDENCIES`
- **Args**: `(KERNEL-NAMES)`

  > Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their  >    declared parameter types reach, for the .metacrisp.  >   >    Endeavour 220: after the original walk, every specialization of a templated alias in a declared  >    parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the  >    name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is  >    needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.  >    Endeavour 222: a soa-vector's own record is not collected (like storage and cell).  >    Endeavour 225 (BUG 203): the kernels' implicit scratch params are walked too, so a struct used only  >    as a scratch tile's element is listed.


---
### DEFUN `SORT-STRUCTS-BY-DEPENDENCY`
- **Args**: `(STRUCT-NAMES)`

---
### DEFUN `STRIP-PACKAGE-QUALIFIERS`
- **Args**: `(TYPE-SPEC)`

  > Recursively strips package qualifiers from symbols in a type specification.  >    Returns the type spec with bare symbol names (no CRISP.COMPILER:: prefixes).  >      >    Examples:  >      CRISP.COMPILER:INT -> INT  >      (CRISP.COMPILER:CELL CRISP.COMPILER:FLOAT :GLOBAL :READ-WRITE)   >        -> (CELL FLOAT :GLOBAL :READ-WRITE)  >      (C-POINTER ADDRESS-SPACE GLOBAL) -> (C-POINTER ADDRESS-SPACE GLOBAL)


---
### DEFUN `PRINT-WITHOUT-PACKAGES`
- **Args**: `(OBJ STREAM)`

  > Prints an object to stream without any package qualifiers.  >    Uses *package* context to avoid printing qualifiers.


---
### DEFUN `%220-SPECIALIZATION-NAME`
- **Args**: `(SPEC)`

  > Endeavour 220.  The implicit name of the specialization SPEC: the alias name and every argument  >    (flattened) joined by underscores, in the alias's package -- (in-vec float :compact) =>  >    IN-VEC_FLOAT_COMPACT, (in-vec float :compact :cache (:streaming :prefetch 256)) =>  >    IN-VEC_FLOAT_COMPACT_CACHE_STREAMING_PREFETCH_256.  Mirrors the POINT_INT naming of templated structs.


---
### DEFUN `%220-EXPAND-SPECIALIZATIONS`
- **Args**: `(SPEC)`

  > Endeavour 220.  SPEC with every specialization of a def-type alias replaced, recursively, by its full  >    expansion (%220-expand-template-alias-application) -- no names.  (out-vec float :compact) =>  >    (vector float :align :compact :address-space :global).  Used for alias TARGETS in the .metacrisp.


---
### DEFUN `%220-NAME-TEMPLATE-ALIAS-APPLICATIONS`
- **Args**: `(SPEC)`

  > Endeavour 220.  SPEC with every specialization of a def-type alias replaced by a NAMED plain alias,  >    e.g. (in-vec float :compact) => IN-VEC_FLOAT_COMPACT, registered in *crisp-type-aliases* /  >    *crisp-template-aliases* exactly as a plain def-type would be, with its FULL expansion as the target  >    (%220-expand-specializations).  Used for a parameter's :type in the .metacrisp.  >    Idempotent: a name already registered with the same expansion is reused; a clash with a DIFFERENT  >    expansion (a user alias that happens to carry the generated name) gets a numeric suffix.


---
### DEFUN `%HOST-VISIBLE-TYPE`
- **Args**: `(TYPE-SPEC)`

  > TYPE-SPEC with every derived NUMERIC type replaced by its primitive.  A hoist reads metadata alone  >    and has no type registry, so `(vector q-c ..)` reached the generated C++ as an undeclared `q_c`  >    (endeavour 202).  The primitive is the true host ABI.  Derived STRUCT types are left alone: their  >    name is what the host's struct lookup wants.  >    Endeavour 220: first, every specialization of a templated alias, e.g. (in-vec float :compact), is  >    replaced by its implicit NAME (%220-name-template-alias-applications): a metacrisp reader resolves  >    alias names only.


---
### DEFUN `SERIALIZE-ALIASES`
- **Args**: `(STREAM ALIASES-HASH)`

  > Writes the .metacrisp (:aliases ..) section: one (def-type NAME TARGET) per alias in ALIASES-HASH,  >    sorted by name, TARGET in its host-visible form (%host-visible-type).  >   >    Endeavour 220: TARGET is written with every specialization of a templated alias fully expanded  >    (%220-expand-specializations), never as a name -- the L0 hoist emits a C++ typedef for an alias whose  >    target is a symbol, which is right for (def-type iii int) and wrong for a storage handle.


---
### DEFUN `%SERIALIZE-RECORDS`
- **Args**: `(STREAM STRUCTS-HASH)`

  > Emits the (:records ...) section for user-defined records found in STRUCTS-HASH.  >    Only runtime members are emitted (no :c-t members). Brand types resolved to base.


---
### DEFUN `SERIALIZE-STRUCTS`
- **Args**: `(STREAM STRUCTS-HASH)`

  > Emits (:records ...) for def-records and (:structs ...) for def-structs.  >    Records are split into their own section; brand and :c-t members handled.  >    For def-structs: c-t members are excluded (they are compile-time constants  >    not in the runtime memory layout).


---
### DEFUN `EXTRACT-DEFINED-KERNELS`
- **Args**: `(FORMS)`

---
### DEFUN `%ONLY-FORWARD-KERNELS`
- **Args**: `(NAMES)`

  > Removes AD-minted backward twins from NAMES.  >   >    A name is dropped only when it is <OTHER>_GRAD *and* <OTHER> is itself in  >    NAMES -- i.e. it is the backward companion of a kernel we are already  >    emitting.  This keeps the forms path and the *COMPILED-KERNELS* fallback  >    producing the same set of sidecars.  See BUG 042.


---
### DEFUN `GENERATE-METADATA-FOR-FILE`
- **Args**: `(INPUT-PATH OUTPUT-PATH &KEY (OUTPUT-TARGETS NIL)
              (SOURCE-FILE NIL) (FORMS NIL))`

  > Generates .metacrisp sidecar files for each kernel in INPUT-PATH.  >    In differentiate mode (*differentiate-p*), generates metadata for the backward  >    (_GRAD) kernel rather than the forward kernel, while preserving the file-name  >    convention established by main.lisp (output-path already carries the _grad prefix).  >   >    When FORMS is supplied the kernel list is read from the source forms.  When it  >    is not (the --single-pass path), it falls back to *COMPILED-KERNELS* -- the  >    kernels registered by the DEF-KERNEL macro -- NOT to *FUNCTION-TABLE*, which  >    holds every function including compiler internals and produced one bogus  >    .metacrisp per accessor.  That fallback is filtered through  >    %ONLY-FORWARD-KERNELS so AD-minted K_GRAD twins do not each get a sidecar of  >    their own.  See BUG 042.


---
### DEFUN `GET-PHYSICAL-WIDTH`
- **Args**: `(TYPE)`

  > Returns the number of physical ABI slots for TYPE.  >    Cell -> 3, Storage -> 2, user-defined records -> recursively counted, others -> 1.  >    BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is N x ELEM's width -- codegen passes each  >    element as its own kernel parameter.


---
### DEFUN `GENERATE-PHYSICAL-SIGNATURE`
- **Args**: `(SIG-OR-PARAMS)`

  > Generates the physical ABI signature from kernel parameters.  >    Records are flattened to primitive scalar entries.  >    Fixed: tensor address-space is at (fourth canonical) in the positional 6-tuple.  >    BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is flattened like a record's array member --  >    one entry per element, as codegen passes them.


---
### DEFUN `VALIDATE-14-PHYSICAL-SIGNATURE`
- **Args**: `(PATHS)`

---
### DEFUN `%REDUCTION-LAUNCH-INIT-FOR`
- **Args**: `(KERNEL-NAME PARAM-NAME)`

  > Endeavour 179.  The :launch-init plist recorded for KERNEL-NAME's parameter PARAM-NAME, or NIL.


---
### DEFUN `%208-PARAM-BLOCK-INFO`
- **Args**: `(TYPE)`

  > Endeavour 208 phase 4.  The block plist when the parameter TYPE is a matrix of a microfloat block.


---
### DEFUN `GENERATE-DECLARED-SIGNATURE-BASE`
- **Args**: `(SIG &OPTIONAL DECLARED-PARAMS)`

  > Generates the declared-signature plist for a kernel's metadata.  >    Omits :access — storage handles are always treated as read-write by hoist code.  >   >    Endeavour 208: generate-declared-signature (below) wraps this; it adds :microfloat to a block  >    operand and its scales vector.


---
### DEFUN `GENERATE-DECLARED-SIGNATURE`
- **Args**: `(SIG &OPTIONAL DECLARED-PARAMS)`

  > Endeavour 208 phase 4 wrapper.  The original entries, plus :microfloat on a parameter that holds a  >    block's codes -- (:block :base :scale :vec :scales S :layout L) -- and on its scales vector --  >    (:scales-of A :block .. :layout L) -- so the hoist sizes, fills and checks them (Q1 (b)).


---
### DEFUN `GENERATE-IMPLICIT-SIGNATURE`
- **Args**: `(SIG DECLARED-PARAMS)`

  > Generates the :implicit-params plist for metadata serialization.  Endeavor 140: the CUtensorMap  >    descriptor's :swizzle now comes from *tma-resolved* (:128b for wgmma tiles) instead of hardcoded.  >    Endeavour 207: a scratch entry's :type goes through %host-visible-type, as the declared  >    signature's does, so a def-qint ring is sized and declared at its primitive's width.  >    Endeavour 210: a :kind :tensor-map entry says how it is passed -- :address-space :param,  >    :passing :by-value, :bytes 128, :align 64.


---
### DEFUN `%193-SERIALIZE-DIE-SITES`
- **Args**: `(STREAM)`

  > Endeavour 193.  The (:die-sites ...) section: the record's global name and every site, oldest  >    first, as (ID "FILE" LINE "MESSAGE"-or-NIL).  Nothing when the module cannot die.


---
### DEFUN `%193-SERIALIZE-LOG-SITES`
- **Args**: `(STREAM)`

  > Endeavour 193.  The (:log-sites ...) section: the log's global name, its data capacity in words,  >    and every site, oldest first, as (ID "FILE" LINE PIECES).  Nothing when the module never logs.


---
### DEFUN `SERIALIZE-KERNELS`
- **Args**: `(OUTPUT-STREAM KERNEL-NAMES &KEY SOURCE OUTPUT-TARGETS)`

  > Emits the (:kernels ...) section of the metacrisp file.  >    Extended to include :global-size, :local-size, :num-groups dispatch declarations.  >    Endeavor 152: also emits :cluster-size (what the SOURCE asked for) and  >    :effective-cluster-size (what codegen BUILT).  Both, deliberately -- a degraded  >    cluster is otherwise indistinguishable from a working one.


---
### DEFUN `%BWD-RESOLVE-TYPE`
- **Args**: `(TYPE-SPEC &OPTIONAL NEW-ACCESS)`

  > Resolves TYPE-SPEC alias to its inline form.  >    NEW-ACCESS is accepted for signature compatibility but ignored.


---
### DEFUN `%BWD-FIXUP-DECLARED-TYPES`
- **Args**: `(BWD-K-NAME)`

  > Reads BWD-K-NAME's entry in *kernel-declared-signatures*, resolves  >    aliases to inline types, and updates the entry in place.


---
### DEFUN `%SOA-VECTOR-PARTS`
- **Args**: `(TYPE)`

  > Endeavour 222: if TYPE is a soa-vector -- a list form, the canonical (soa-vector S addr align),  >    or the mangled record name SOA-VECTOR_S_ADDR_ALIGN -- returns (list S ADDR ALIGN) with ADDR  >    and ALIGN as keywords (NIL when unspecified).  Otherwise NIL.


---
### DEFUN `%SOA-LAYOUT-METADATA`
- **Args**: `(STRUCT-NAME)`

  > Endeavour 222: the layout plan of STRUCT-NAME (%soa-layout-plan) for a .metacrisp declared  >    entry: one plist per runtime member, (:name "x" :type float :size 4 :align 4 :pad-p nil),  >    type symbols stripped of their package so the hoisters can read them.


---
### DEFUN `%224-AOS-LAYOUT-METADATA`
- **Args**: `(STRUCT)`

  > Endeavour 224: the element layout of a vector of STRUCT for a .metacrisp declared entry: one  >    plist per member, (:name "real" :type float :size 4 :align 4 :start 0 :step 8 :pad-p nil) --  >    :start its byte offset in the struct, :step the struct's size -- type symbols stripped of their  >    package so the runners can read them.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\mma.lisp`

### DEFUN `%MAP-ELEMENTS-FN-NAME`
- **Args**: `(FN-FORM)`

  > The function NAME out of a #'FOO argument to map-elements!, or NIL if FN-FORM is not  >    that shape.  #'FOO reads as (FUNCTION FOO); the head is matched by name so it does not  >    matter which package the reader interned it in.


---
### DEFUN `%MAP-ELEMENTS-CHECK-UNARY`
- **Args**: `(FN-FORM LOCATION)`

  > Refuse a fused function that is not UNARY, before it reaches the funcall lowering.  >   >    map-elements! applies its function to ONE element at a time, so there is no second  >    argument to supply.  Checked against *function-table*, the same registry  >    analyze-funcall-expression consults.  When the name is unknown (not a #'FOO form, or no  >    signature registered yet) this stays silent and lets the normal path report — the goal is  >    a better message for a real mistake, not a new source of false refusals.


---
### DEFUN `%MAP-ELEMENTS-COOP-DIMS`
- **Args**: `(TY)`

  > (ROWS COLS USE) if TY is a (coop-matrix ELEM ROWS COLS USE) type spec, else NIL.


---
### DEFUN `%EMIT-PER-FRAG-MAP`
- **Args**: `(ENTRY FN-FORM)`

  > Per-fragment expansion of (map-elements! V #'FN) for a register tile: apply FN elementwise  >    to every fragment of V that this warp holds.  >   >    Mirrors %emit-per-frag-fill — no logical fragment index is needed, because an elementwise  >    map is indifferent to which fragments of the tile this warp owns, so n-true / first-true  >    are deliberately ignored.


---
### DEFUN `%MAP-ELEMENTS-CALL`
- **Args**: `(FN-FORM ARG-FORM)`

  > Build the call applying the fused function to ARG-FORM.  >   >    Prefers a DIRECT call (FOO arg) when FN-FORM is #'FOO, because that is the form the AD  >    engine can differentiate; falls back to (funcall FN-FORM arg) otherwise.


---
### DEFUN `%MAP-ELEMENTS-GRAD-NAME`
- **Args**: `(FN-FORM PKG)`

  > The <NAME>_GRAD symbol for the fused function in FN-FORM (a #'NAME), interned in PKG.  >    Matches the convention the AD walk itself uses (src/autodiff.lisp:2553).


---
### DEFUN `%EMIT-MAP-VJP-EXPLODE`
- **Args**: `(FORM TILES)`

  > Rewrite (%map-elements-vjp! ADJ PRIMAL FN [IDX]) when EITHER operand names an exploded tile.  >   >    Resolves ONE side per call, so the adjoint tile and the primal tile may be bound at  >    different LET levels — which they always are, since the VJP binds the primal itself while  >    the walk binds the adjoint outside.  See the header above for the three-step shape.


---
### DEFUN `%SPV-DECIDE-REGISTER-MODE`
- **Args**: `(KERNEL-NAME PROFILE)`

  > Endeavor 144 Phase 4: pick the per-thread register allocation for KERNEL-NAME from the  >    profile's selectable :max-registers-per-thread modes, and record it in  >    *kernel-register-mode* for the metacrisp.  >   >    Three outcomes:  >      demand <= default mode       -> default; silent (nothing to trade).  >      default < demand <= a larger -> select the SMALLEST mode that fits, and say so.  >                                      This is the case that was silently costing 1.5-2x  >                                      on BMG: IGC spilled rather than being asked for the  >                                      larger allocation.  >      demand > every mode          -> WARN; it will spill whatever we choose.  >    Returns the chosen mode, or NIL when there is nothing to decide.


---
### DEFUN `%NVVM-FRAG-FORMAT`
- **Args**: `(LLVM-ELEM-TYPE)`

  > Which MMA operand format a fragment field's LLVM type implies: :FP16, :BF16, :F64 or :TF32.  >   >    Endeavour 159.  Kinds are read from LLVM at runtime rather than compared against a constant --  >    the bindings carry +llvm-half-type-kind+ but no bfloat equivalent, and no llvm-c header is  >    installed to take the value from.  Anything not otherwise recognised is the historical  >    fp32-stored tf32 path.  >   >    Endeavour 165 (step 3): :F64 joins them.  A double-typed field can only be an fp64 fragment --  >    the tf32 path stores fp32 -- so the probe stays a pure function of the record's own LLVM type  >    and no :elem has to be threaded down from the caller.


---
### DEFUN `%NVVM-FRAG-RECORD`
- **Args**: `(OPERAND ELEM)`

  > The PTX fragment record name for OPERAND (:a or :b) at Crisp element type ELEM.  >   >    Endeavour 159.  One place decides this, so analyze-load-fragment-a and -b cannot disagree  >    about which record a given element type maps to.  A 32-bit (or unknown) element keeps the  >    historical tf32 records.  >   >    Endeavour 165 (step 3): fp64's m8n8k4 operands, A 8x4 and B 4x8, one double per lane each.


---
### DEFUN `%FRAG-RECORD-FOR-ACC`
- **Args**: `(ELEM)`

  > The ACCUMULATOR fragment record for element type ELEM.  >   >    Endeavour 165 (2b-ii).  Sibling of %frag-record-for-operand, which has dispatched A and B  >    records by element type since endeavour 159; the accumulator was the one role still naming  >    register-fragment-acc-f32-16x8 outright at five sites.  One place decides this, so the tile  >    minter and the fragment constructor cannot disagree about which record an element type maps  >    to -- the same argument 159 made for the operands.  >   >    A 16-bit MMA accumulates in fp32, so half/bfloat16 keep the f32 record on purpose.  >   >    Endeavour 204: integer register tiles existed on SPIR-V only.  Endeavour 207: on NVIDIA an int  >    tile is the s32 accumulator of mma.sync m16n8k32 (a uint tile is refused).


---
### DEFUN `REGISTER-MMA-TYPES`

  > Registers the MMA register-fragment record types.  Called from initialize-compiler  >    AFTER register-builtins (initialize-compiler clrhash-es *crisp-structs* on every  >    init, so a load-time registration would not survive).  >   >    tf32 m16n8k8 register counts: A (16x8) -> 4 regs, B (8x8) -> 2 regs, C/D (16x8) -> 4  >    regs.  tf32 is fp32-stored, so all fragment fields are float.  >   >    Endeavour 159: the 16-bit m16n8k16 twins, fp16 and bf16.  A is 16x16 = 8 elements/lane, B is  >    16x8 = 4, both ONE FIELD PER ELEMENT so the member count IS the element count that  >    %map-elements-fragment-fields reads.  REGISTERS are half that at 16 bits (two elements per  >    32-bit register) and are tracked separately by %ptx-note-register-demand.  >   >    The ACCUMULATOR is deliberately NOT twinned: every 16-bit MMA here accumulates in fp32, so  >    register-fragment-acc-f32-16x8 is reused unchanged -- the same reason %coop-elem-of does not  >    route accumulators.  >   >    Endeavor 144 Phase 0: also registers the BUILTIN hardware profiles, which must happen  >    after initialize-compiler's clrhash of *hardware-profiles* — this is the first hook that  >    runs there.  See register-builtin-hardware-profiles for the src-patch note.


---
### DEFUN `REGISTER-BUILTIN-HARDWARE-PROFILES`

  > Endeavor 144 Phase 0 (D2): register Crisp's predefined hardware profiles.  >   >    Called from register-mma-types, which initialize-compiler invokes AFTER it clrhash-es  >    *hardware-profiles* — so builtins survive the clear and a same-named user profile still  >    overrides them.  >   >    NOTE FOR THE SRC PATCH: this belongs as its own call in initialize-compiler next to  >    register-builtins.


---
### DEFVAR `*PTX-REGISTER-DEMAND*`

  > Endeavor 144 Phase 3: (kernel-name . source-location) -> 32-bit registers/thread explicitly  >    reserved at that site on the NVIDIA path (register tiles and wgmma accumulators).  Keyed per  >    site and ASSIGNED, so Crisp's multipass re-analysis is idempotent — same discipline as  >    *spv-register-demand*.


---
### DEFUN `%KERNEL-REGISTERS-PER-THREAD`
- **Args**: `(KERNEL-NAME)`

  > Total explicitly-reserved registers/thread for KERNEL-NAME.  NVIDIA: 32-bit registers from  >    *ptx-register-demand*.  Intel/SPV: derived from the GRF element tally.  0 when nothing was  >    reserved.


---
### DEFUN `%SPV-MMA-SHAPE`
- **Args**: `(&OPTIONAL ELEM)`

  > The (values M N K) cooperative-matrix INSTRUCTION shape for the SPV path.  >   >    Endeavour 155: takes an optional ELEMENT TYPE and selects the profile shape that matches it.  >    The element type is genuinely part of the choice -- an fp16 fragment is not a tf32 fragment with  >    different contents, it is a different instruction shape (K=16 vs K=8) -- and picking (first  >    shapes) regardless is what produced 16-bit matrices in tf32 shapes, which no DPAS implements.  >   >    ELEM is optional so the ~18 existing call sites that do not know an element type keep their  >    previous behaviour exactly; only the sites that mint or load a typed fragment pass it.


---
### DEFUN `ANALYZE-MAKE-REGISTER-FRAGMENT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P1 / F-SPV: (make-register-fragment M N INIT &key operand elem tally).  :spirv -> a filled coop  >    matrix; else the NVIDIA %construct-struct record.  Endeavor 142: :operand (a|b|acc, default  >    acc) picks the coop-matrix Use + shape so an A/B operand tile mints fragments matching  >    load-fragment-a/b.  >   >    Endeavor 144: each fragment is tallied against the current kernel — as coop-matrix BYTES on  >    SPV (Phase 4's GRF model) and as 32-bit REGISTERS on PTX (Phase 3's occupancy model).  Both  >    skip when the form carries :tally nil, which marks fill-tile's per-fragment set!s: those  >    RE-INITIALIZE fragments the tile already owns and allocate nothing.  >   >    Endeavour 155: :elem carries the ELEMENT TYPE down from the register tile that generated this  >    fragment, and reaches the coop-matrix component type and the GRF byte tally.  It defaults to  >    FLOAT — exactly what every caller got before, since the type used to be discarded at  >    make-register-tile and bf16 tiles silently produced float32 matrices.  The PTX branch is  >    UNCHANGED: its fragment records are tf32/f32 by construction and endeavour 155 does not touch  >    the NVIDIA path.


---
### DEFUN `%COOP-REFUSE-COL-MAJOR`
- **Args**: `(TENSOR-NODE)`

  > Signals the BUG 035 refusal for a :col-major cooperative-matrix operand on SPIR-V.  >   >    Split out from %COOP-LAYOUT-OF so the message lives in one place and the  >    negative spec has a stable substring to match.


---
### DEFUN `%COOP-LAYOUT-OF`
- **Args**: `(TENSOR-NODE)`

  > The coop load/store MemoryLayout for an operand, derived from its tensor type's  >    :contiguous-term (NOT hardcoded): :last (row-major) -> 0 (RowMajor); :first (col-major)  >    -> 1 (ColMajor).  So the layout matches how the matrix is actually stored — the stride  >    in %coop-tensor-ptr+stride follows (s0 for RowMajor, s1 for ColMajor).  >   >    Resolves the operand type with %TS-CANONICALIZE-TENSOR-TYPE rather than  >    CANONICALIZE-TYPE-SPECIFIER: at a load site the operand is usually a kernel  >    parameter carrying a MANGLED type symbol, which only the former can expand.  >    The result is normalised to a keyword because the unmangler yields plain  >    symbols.  Unresolvable types keep the historical :last / RowMajor default.  >   >    On :spirv a resolved :first (col-major) is REFUSED at compile time rather than  >    emitted — see %COOP-REFUSE-COL-MAJOR for the measurements behind that.  >    See BUG 035.


---
### DEFUN `%STORE-FRAG-ELEM-CAST`
- **Args**: `(ELEM FORM)`

  > FORM, one fragment element being stored, raw-cast to ELEM when ELEM is a DERIVED integer type  >    ((accum q-a) -> q-a-accum).  The s32 fragment record holds plain int; the destination element  >    holds exactly its own type.  A plain element gets FORM back unchanged, so its code is as before.  >    Endeavour 207 follow-up.


---
### DEFUN `ANALYZE-STORE-FRAGMENT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P1 / F-SPV: (store-fragment FRAG DEST (TY TX)).  :spirv -> CooperativeMatrixStoreKHR  >    (accumulator, row-major); else the NVIDIA per-lane writes.  >   >    Endeavour 196: FRAG may be (to-half F) / (to-bfloat16 F).  The conversion wraps each element  >    read in the per-lane writes, so it costs one cvt per element at the store and nothing else.  >    NVIDIA only: on SPIR-V the store is one CooperativeMatrixStoreKHR of the whole fragment, which  >    would need the fragment converted first (OpFConvert on a cooperative matrix) -- not built.  >   >    Endeavour 197: each lane's elements are adjacent column PAIRS (col, col+1), so on NVIDIA a pair  >    is one (%store-pair ...) under a per-fragment (%pair-ok-p ...) of the lane's first pair; the  >    scalar set!s are the fallback branch (odd origin, unaligned base, strided last dimension).  The  >    row+8 pair shares the guard: 8 rows move the address by 8 x the row stride, an even number of  >    elements.  >   >    Endeavour 207 follow-up: an element of a DERIVED integer tile such as (accum q-a) is raw-cast  >    to that type (%store-frag-elem-cast); the fragment record holds the primitive.


---
### DEFUN `%FRAG-SRC-DERIVED-P`
- **Args**: `(PROBE ELEM)`

  > T when the operand PROBE's SOURCE element type (a def-qint such as q-a) is not ELEM, the  >    primitive its fragment record holds, so each read needs a raw cast.  Endeavour 207 follow-up.


---
### DEFUN `%FRAG8-READ`
- **Args**: `(SRC ELEM CAST-P RR CC)`

  > One element read of an int8 fragment load: (~ SRC RR CC), raw-cast to ELEM when CAST-P.  A raw  >    cast applies no scale -- the bytes are the bytes; the qint's scale lives in the accumulator's  >    type.  Endeavour 207 follow-up.


---
### DEFVAR `*216-LDMATRIX*`

  > Endeavour 216.  When true, a 16-bit load-fragment-a / -b whose source is an eligible shared-memory  >    scratch matrix is ONE ldmatrix per fragment instead of 8 (A) / 4 (B) scalar ld.shared.b16.  NIL  >    restores the per-element reads exactly -- the switch a twin-PTX A/B build flips.


---
### DEFUN `%216-LDMATRIX-ELIGIBLE-P`
- **Args**: `(SRC PROBE ELEM OPERAND CONTEXT)`

  > Endeavour 216.  T when load-fragment-OPERAND (:a or :b) of SRC (analyzed as PROBE, element ELEM) can  >    be one ldmatrix: PTX, a 16-bit element, SRC a :local (shared-memory) :COMPACT ROW-MAJOR matrix whose  >    static (ROWS COLS) are known and whose row is a multiple of 16 bytes -- ldmatrix takes each 8-element  >    row segment from a 16-byte-aligned address, and a fragment's segments start at multiples of 8 columns,  >    so the row pitch is the only thing that can break the alignment.  >   >    :COMPACT is checked on its own because a (transpose X) view keeps X's contiguous-term (:last) and marks  >    only its alignment slot :strided -- its rows are NOT contiguous, and ldmatrix would read X's rows  >    instead.  (Such a view also has no static scratch dims today, so it was refused already, but only by  >    accident.)  Every refusal is logged and keeps the per-element reads, which are correct for any layout.


---
### DEFUN `%216-LDMATRIX-NODE-BASE`
- **Args**: `(OPERAND SRC PROBE ELEM COORDS ENV CONTEXT LOCATION)`

  > Endeavour 216.  The semantic-hw-op for one ldmatrix fragment load.  Lane L supplies one 16-byte row  >    address; ldmatrix hands each lane, per 8x8 matrix, row L/4 columns 2(L%4), 2(L%4)+1 -- the mma.sync  >    pair (groupID, 2*tid) -- in one .b32 register, low column in the low half.  >   >      :a  x4, matrices in Ra0..Ra3 order: (rows +0, cols +0) (rows +8, cols +0) (rows +0, cols +8)  >          (rows +8, cols +8) of the 16x16 tile at (16 TY, 16 TK).  Lane L: row 16 TY + L%8 + 8((L/8)%2),  >          col 16 TK + 8(L/16).  >      :b  x2.trans on the row-major (K N) tile: matrices k +0 and k +8 at column 8 TX.  .trans gives lane  >          L rows 2(L%4), 2(L%4)+1 of column L/4 -- the B pair (2*tid, groupID).  Lane L (L%16 used):  >          row 16 TK + L%8 + 8((L/8)%2), col 8 TX.  >   >    Endeavour 217: %216-ldmatrix-node (below) records the tile's swizzle on this node.


---
### DEFUN `%216-LDMATRIX-NODE`
- **Args**: `(OPERAND SRC PROBE ELEM COORDS ENV CONTEXT LOCATION)`

  > Endeavour 217 wrapper: an ldmatrix of a swizzled tile records S on its hw-op node.


---
### DEFUN `%216-TO-I64`
- **Args**: `(BUILDER V)`

  > Endeavour 216.  Integer LLVM value V widened (sign-extended) to i64; an i64 passes through.


---
### DEFUN `%216-LDMATRIX-LOWER`
- **Args**: `(BUILDER MODULE ARG-VALS RESULT-TYPE NREGS TRANS)`

  > Endeavour 216.  One ldmatrix.sync.aligned.m8n8.{x4,x2}[.trans].shared.b16 into the fragment record  >    RESULT-TYPE: NREGS .b32 registers, each split into the record's two 16-bit fields in order (element 0  >    of the <2 x half> = the low half = the lower column / row).  %emit-nvvm-mma re-packs those pairs, and  >    LLVM folds the split and the re-pack away.


---
### DEFUN `%216-SHARED-ELEM-PTR`
- **Args**: `(BUILDER TENSOR-VAL R C ELEM-LLVM)`

  > Endeavour 216.  The shared-memory address of element (R, C) of the 2-D tile TENSOR-VAL: base + (R*s0 +  >    C*s1) elements.  Endeavour 217: swizzled when the ldmatrix being lowered reads a swizzled tile  >    (*217-shift*, bound by the semantic-hw-op :around).


---
### DEFUN `ANALYZE-LOAD-FRAGMENT-A-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 207 follow-up: a def-qint operand's int8 reads are raw-cast to the  >    fragment's primitive (%frag8-read).  >    P2 / F-SPV: [155: component type derived from the operand, not hardcoded float]  >     (load-fragment-a SRC (TY TK)).  :spirv -> CooperativeMatrixLoadKHR (A,  >    16x8, row-major); else the NVIDIA per-lane read.  >   >    Endeavour 159: the NVIDIA branch DISPATCHES ON THE OPERAND'S ELEMENT WIDTH, using the same  >    %coop-elem-of the SPV branch already used.  A 16-bit operand reads the m16n8k16 A layout  >    (8 elements/lane) instead of the m16n8k8 tf32 one (4 floats/lane); fp16 and bf16 share that  >    layout exactly and differ only in which record they fill.  >   >    PTX ISA mma.m16n8k16 A layout, 32 lanes, groupID = lane/4, tid = lane%4.  Each lane holds  >    8 elements as 4 register pairs, and the PAIR ORDER IS LOAD-BEARING -- it is the order the  >    intrinsic's 4 A operands are consumed in:  >        Ra0 = (groupID,   2*tid), (groupID,   2*tid+1)  >        Ra1 = (groupID+8, 2*tid), (groupID+8, 2*tid+1)  >        Ra2 = (groupID,   2*tid+8), (groupID,   2*tid+9)  >        Ra3 = (groupID+8, 2*tid+8), (groupID+8, 2*tid+9)  >    Note the K stride is 16 (not 8) and each lane spans TWO adjacent columns.  >   >    Endeavour 216: analyze-load-fragment-a (below) tries ldmatrix first and falls back to this.


---
### DEFUN `ANALYZE-LOAD-FRAGMENT-A`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 216 wrapper: a 16-bit A fragment from an eligible shared-memory scratch matrix is one  >    ldmatrix.x4 (%216-ldmatrix-node); everything else is the per-element read below it (the wrapped  >    original, analyze-load-fragment-a-base).


---
### DEFUN `ANALYZE-LOAD-FRAGMENT-B-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P2 / F-SPV: [155: component type derived from the operand, not hardcoded float]  >     (load-fragment-b SRC (TK TX)).  :spirv -> CooperativeMatrixLoadKHR (B,  >    8x8, col-major); else the NVIDIA per-lane read.  >   >    Endeavour 159: 16-bit dispatch, mirroring load-fragment-a.  PTX ISA mma.m16n8k16 B layout  >    (16x8), 32 lanes, groupID = lane/4, tid = lane%4; each lane holds 4 elements as 2 pairs, and  >    the pair order is the intrinsic's B operand order:  >        Rb0 = (2*tid,   groupID), (2*tid+1, groupID)  >        Rb1 = (2*tid+8, groupID), (2*tid+9, groupID)  >    B is K-major here (K=16 rows, N=8 cols), so the ROW stride is what doubles, not the column.  >   >    Endeavour 216: analyze-load-fragment-b (below) tries ldmatrix first and falls back to this.


---
### DEFUN `ANALYZE-LOAD-FRAGMENT-B`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 216 wrapper: a 16-bit B fragment from an eligible row-major (K N) shared-memory scratch  >    matrix is one ldmatrix.x2.trans (%216-ldmatrix-node); everything else is the per-element read (the  >    wrapped original, analyze-load-fragment-b-base).


---
### DEFUN `%PREFETCH-BLOCK-SHAPE`
- **Args**: `(ELEM-BYTES LOCATION)`

  > The legal Subgroup2DBlockPrefetchINTEL block shape (ROWS . COLS) for an ELEM-BYTES element.  >   >    Only verified widths are supported, and anything else is a REFUSAL rather than a guess: the  >    legal shape is element-width dependent, a 16-bit block is at most 16 COLUMNS wide, and an  >    illegal :size resolves to an IGC builtin that does not exist (e.g.  >    __internal_intel_sub_group_2d_block_prefetch_16b_32r32x1c).  That fails at MODULE BUILD, long  >    after compilation, with a message about a missing symbol rather than about the kernel -- see  >    benchmarks/matmul/_kdepth/pf1_k32.crisp.  Refusing here converts it into a compile-time error  >    that names the cause.  >   >    2 bytes: 32x16 is the shape verified in use.  A 16x16 block would let a 128x32 footprint tile  >    into exactly 16 blocks -- one per warp, with no duplication (see %prefetch-warp-plan) -- but its  >    legality is unverified and can only be established on metal, so it is not assumed here.  >   >    1 byte (Endeavour 207): 32x32 -- 32 rows of 32 bytes, the same 32-byte row as the 16-bit block.  >    Verified with ocloc (-device bmg) on 2026-11-03: every 8-bit block of height <= 32 and width  >    <= 64 builds (1x32, 8x32, 16x32, 32x16, 32x32, 32x64, 16x64, 4x64), while 64x32, 256x32 and  >    32x128 fail with 'For element size of 8 bits, unsupported block configuration'.


---
### DEFUN `%PREFETCH-WARP-PLAN`
- **Args**: `(H W BR BC N-WARPS LOCATION)`

  > Plan the distribution of an H x W footprint over N-WARPS, in BR x BC hardware blocks.  >    Returns (values NBY NBX N-BLOCKS ROUNDS).  >   >    ROUNDS is how many prefetches each warp issues: ceiling(n-blocks / n-warps).  Warp w handles  >    block (w + j*n-warps) mod n-blocks for j below ROUNDS.  >   >    THE `mod n-blocks` IS LOAD-BEARING AND IS NOT A ROUNDING ERROR.  Irregularity is the normal  >    case, not an edge case -- in the shipped fp16 geometry the A footprint (128x32) is 8 blocks over  >    16 warps while the B footprint (32x256) is exactly 16.  Both occur in ONE kernel.  When there  >    are fewer blocks than warps the surplus warps re-prefetch a block someone else already asked  >    for.  That DUPLICATION IS DELIBERATE: a prefetch is a hint, so the cost is one instruction and a  >    second touch of an already-warm line, whereas the alternative -- letting surplus warps idle --  >    needs a branch, and a branch around a prefetch is BUG 051.


---
### DEFUN `ANALYZE-PREFETCH-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavor 142 (Phase B): (prefetch-tile SRC (COORD-Y COORD-X) :size (H W) &key warp-partitioned)  >    -> an Intel 2D block cache prefetch (Subgroup2DBlockPrefetchINTEL).  A fire-and-forget hint with  >    NO destination -- it warms the LSC so a subsequent register block-load (load-tile -> GRF) hits  >    cache instead of stalling on global memory; it never changes results.  Intel/SPV-only +  >    hardware-profile-required.  Lowered by reusing the coop-op node with a :prefetch kind.  >   >    Endeavour 158: :warp-partitioned distributes the footprint across the workgroup's warps, each  >    warp computing its own block index from warp-id.  See the block comment above.  >   >    Endeavour 192: a per-operation :cache key is refused (the hint comes from SRC's type).


---
### DEFUN `ANALYZE-MMA-ACCUMULATE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P2 / F-SPV: (mma-accumulate C A B).  Node typed as the accumulator fragment — a coop matrix on  >    :spirv, else the SAME RECORD AS C.  Codegen forks in generate-node-ir.  >   >    Endeavour 165 (step 3): the NVIDIA type was hardcoded to the fp32 record, which made an fp64  >    accumulate mistype itself.  Deriving it from C states the real rule and covers any accumulator  >    record, present or future.  The fallback keeps the historical answer when C's type cannot be  >    resolved to an accumulator record.  >   >    Endeavour 204: on :spirv too, C's type is the answer when it is a coop matrix, and the three  >    element types are checked against each other.


---
### DEFUN `%EMIT-NVVM-MMA-F64`
- **Args**: `(BUILDER MODULE A-VAL B-VAL C-VAL)`

  > Emit the fp64 tensor-core MMA: llvm.nvvm.mma.m8n8k4.row.col.f64.  >   >    Endeavour 165 step 3.  Operands are ONE double each and the accumulator is TWO, so unlike the  >    tf32 and 16-bit paths there is no packing, no bitcast and no vector: doubles are passed as  >    doubles.  That is the whole reason this is a separate function rather than another arm of  >    %emit-nvvm-mma's operand-format cond -- it shares none of that machinery.  >   >    THE NAME IS THE ONE VERIFIED SPELLING.  On bin/llc.exe (LLVM 21.1.5, -mcpu=sm_90) this lowers  >    to `mma.sync.aligned.m8n8k4.row.col.f64.f64.f64.f64`, while the sm_90 f64 shapes  >    (m16n8k4 / k8 / k16) assemble cleanly and emit an `.extern .func` CALL with no diagnostic at  >    all.  A wrong spelling here is therefore SILENT, so this must never be checked by prefix --  >    the same trap endeavour 159 documented for the 16-bit names.


---
### DEFVAR `*NVVM-INT8-SIGNS*`

  > (A-SIGNED . B-SIGNED) for the sync int8 MMA being emitted, or NIL (= both signed).  Bound by the  >    generate-node-ir :around method on semantic-mma-accumulate, because the emitter receives only LLVM  >    values and char / uchar are the same LLVM i8.


---
### DEFUN `%NVVM-INT8-SIGNS-OF`
- **Args**: `(NODE)`

  > (A-SIGNED . B-SIGNED) of a sync MMA node, read from its operand FRAGMENT RECORD names (-U8- is  >    unsigned).  NIL when the operands are not int8 fragments.


---
### DEFUN `%EMIT-NVVM-MMA-INT8`
- **Args**: `(BUILDER MODULE A-VAL B-VAL C-VAL)`

  > The NVIDIA sync int8 MMA: llvm.nvvm.mma.m16n8k32.row.col.{s8|u8}[.{s8|u8}], s32 accumulate.  >   >    OPERANDS ARE PACKED BYTES.  Each 32-bit register holds four adjacent K elements; they are built as  >    a <4 x i8> with the LOWER-numbered element in lane 0 (the order the ISA tables list them and the  >    order analyze-load-fragment-a/-b fill the fields in) and bitcast to i32, which puts element 0 in  >    the low byte.  A is 4 registers, B is 2, C/D are 4 x i32.  >   >    THE NAME.  Same-sign pairs are spelled once (.s8, .u8); mixed pairs name both (.s8.u8, .u8.s8).  >    All four lower to mma.sync.aligned.m16n8k32.row.col.s32.<a>.<b>.s32 on bin/llc.exe -mcpu=sm_80  >    (checked 2026-11-03).  As with every NVVM MMA name, a wrong spelling is SILENT (an external call),  >    so the spec validator matches the full mnemonic.  No .satfinite: the accumulator wraps, as the  >    wgmma integer path does.


---
### DEFUN `%EMIT-NVVM-MMA`
- **Args**: `(BUILDER MODULE A-VAL B-VAL C-VAL)`

  > The NVIDIA sync MMA.  Endeavour 159: dispatches on the A fragment's ELEMENT TYPE, emitting  >    the tf32 m16n8k8, fp16 m16n8k16, or bf16 m16n8k16 instruction.  Returns (values acc nil).  >   >    DETECTION is by probing the LLVM type of A's field 0 rather than by threading an :elem down:  >    the caller (generate-node-ir on semantic-mma-accumulate) passes only LLVM values, and the  >    fragment record already carries the answer.  The probe extract is REUSED as a0, so it costs  >    no dead instruction.  >   >    THE THREE PATHS DIFFER IN OPERAND REPRESENTATION, and that is the trap on this rung:  >      tf32  i32          -- each float bitcast to i32  >      fp16  <2 x half>   -- pairs packed into a vector, handed over AS a vector  >      bf16  i32          -- pairs packed into <2 x bfloat> and then BITCAST to i32  >    All three were verified by compiling a standalone .ll through clang --target=nvptx64 and  >    reading the emitted mnemonic.  Two plausible spellings (...f16.f32, ...bf16.f32) pass the  >    LLVM verifier as UNRESOLVED EXTERNAL CALLS -- they emit no instruction while still leaving an  >    'mma.m16n8k16...' substring in the PTX -- so nothing here may be checked by prefix.  >   >    Fragment records declare ONE FIELD PER ELEMENT, so all pair-packing happens HERE and only  >    here.  The pairing order follows the PTX ISA register order documented on  >    analyze-load-fragment-a/-b; those must agree, and nothing local can prove they do --  >    MMA_CORRECT on metal is what checks it.  >   >    The ACCUMULATOR is f32 in every path here: a 16-bit MMA accumulates in fp32.  fp64 is the  >    exception and accumulates in fp64, which is one more reason it lives in its own emitter.


---
### DEFUN `%COOP-MMA`
- **Args**: `(BUILDER MODULE A-VAL B-VAL C-VAL ELEM-LLVM M N K)`

  > Dispatches to %coop-mma-impl on the active lowering.  Kept as a plain function with its  >    original signature so no call site changes.


---
### DEFVAR `*REGISTER-TILE-DIMS*`

  > Maps a minted register-tile type symbol -> (list M N); used by store-tile's walk.


---
### DEFUN `%REGISTER-TILE-DIMS-MUST-DIVIDE`
- **Args**: `(M N LOCATION &OPTIONAL (FR 16) (FC 8))`

  > Refuse a register tile whose dims do not cover at least one whole FR x FC fragment.  >   >    A tile of (M N) holds (floor M FR) x (floor N FC) fragments.  When either floor is zero the  >    tile holds NOTHING, and every construct that walks it -- store-tile, fill-tile,  >    mma-accumulate-via-tile -- expands to no code, so the kernel compiles clean and does nothing.  >    That is the one outcome a compiler must never produce silently, so this is an error and not a  >    warning: there is no reading of a zero-fragment tile under which the user got what they asked  >    for.  >   >    Endeavour 165.  fp64's only tensor-core shape is m8n8k4, whose accumulator is 8x8 -- under the  >    hardcoded 16x8 fragment in BOTH dimensions -- so every fp64 MMA kernel would have walked into  >    this.  The defect itself is older and has nothing to do with fp64: a plain fp32 8x8 tile  >    reproduces it exactly.


---
### DEFUN `%ACC-FRAG-MN`
- **Args**: `(ELEM)`

  > The ACCUMULATOR fragment geometry (ROWS . COLS) for element type ELEM on the current backend.  >   >    THE SINGLE SOURCE OF TRUTH.  Every geometry decision on the register-tile path -- the tile  >    minter, the fit-check, the BUG 058 refusal, the store-tile walk, the MMA walk, the warp  >    validator and the five %emit-per-frag-* emitters -- resolves here.  That is what steps 2a and  >    2b-i built; this step is the payoff, because adding fp64 is now a change to one function.  >   >    fp64: 8x8, because m8n8k4 is the ONLY fp64 tensor-core shape (LLVM 21.1.5 lowers only  >    llvm.nvvm.mma.m8n8k4.row.col.f64; CUTLASS declares exactly one f64 tensor-op Mma, at  >    GemmShape<8,8,4>).  Its accumulator is 8x8 = 64 elements over 32 lanes = 2 doubles per lane.  >   >    Everything else keeps 16x8, the tf32/16-bit accumulator: 16x8 = 128 over 32 lanes = 4 fp32  >    per lane.  16-bit operands accumulate in fp32 and so land here too, deliberately -- the same  >    reason %coop-elem-of does not route accumulators through the operand element type.  >   >    :spirv does not consult this; it derives its shape per-element from the profile via  >    %spv-mma-shape, and was never 16x8-shaped.


---
### DEFUN `%REGISTER-TILE-TYPE-NAME`
- **Args**: `(M N &OPTIONAL (ELEM 'FLOAT))`

  > The minted record name for an M x N register tile of element type ELEM.  >   >    Endeavour 165 (step 2a): the name now carries the ELEMENT TYPE.  It used to be  >    REGISTER-TILE-ACC-F32-MxN unconditionally, which was a lie the moment a double tile existed  >    and -- worse -- a COLLISION: two tiles with the same dims and different element types would  >    have shared one record.  That is not hypothetical; it is exactly BUG 055, where %coop-call  >    caches the coop-matrix declaration by name alone and two element types in one module silently  >    collide.  One instance of that bug is enough.  >   >    ELEM defaults to FLOAT so any caller not yet threading it keeps the pre-165 record.


---
### DEFUN `%REGISTER-TILE-TYPE-P`
- **Args**: `(TYPE-NAME)`

  > T if TYPE-NAME is a minted register-tile type.


---
### DEFUN `%ENSURE-REGISTER-TILE-TYPE`
- **Args**: `(M N &OPTIONAL (ELEM 'FLOAT))`

  > Mint (once) the register-tile record for an M x N tile of ELEM -- (M/fr)x(N/fc) fragment  >    fields -- and record its dims AND element type.  Returns the type symbol.  >   >    Endeavour 165 (2a): ELEM is threaded through, and *register-tile-dims* stores (M N ELEM),  >    because the store-tile and MMA walks recover their geometry from that table by TYPE NAME and  >    had no other way to learn the element type.  >   >    Endeavour 165 (2b-ii): the FIELD type now comes from %frag-record-for-acc rather than being  >    hardcoded to the f32 record, so a double tile is a tile of fp64 fragments.  >   >    Endeavour 165 (BUG 058): the divisibility guard delegates to %register-tile-dims-must-divide,  >    which the LET-bound path checks too, at the element's own fragment geometry.


---
### DEFUN `%NORMALIZE-WARP-MASK`
- **Args**: `(MASK LOCATION)`

  > Endeavor 139 (decision A): normalize a :warps topology mask to a list of booleans (t/nil).  >    Elements are true/false or 1/0 (Crisp's bool-is-int).  Any other element errors.


---
### DEFUN `%RESOLVE-WORKGROUP-WARP-COUNT`
- **Args**: `(CONTEXT)`

  > The workgroup's warp count = local-size / warp-size, or NIL if local-size is not statically  >    known.  warp-size is the active profile's :simd-width, else 32.


---
### DEFUN `%WARP-MASK-UNQUOTE`
- **Args**: `(V)`

  > The :warps value is a quoted literal — '(false true) reads as (quote (false true)).  Unwrap.


---
### DEFUN `%WARP-MASK-CONTIGUOUS-TRUE-P`
- **Args**: `(MASK)`

  > T if the TRUE entries of MASK form a single contiguous run — the only layout the fragment  >    distribution supports today (warp_position = warp_id - first_true).


---
### DEFUN `%VALIDATE-WARP-MASK`
- **Args**: `(MASK NFRAGS N-WARPS M N LOCATION &OPTIONAL DIVISOR)`

  > Endeavor 139 (decision A): validate a normalized :warps mask.  Returns (values n-true first-true).  >    Checks: length == n-warps (when statically known); >= 1 true; contiguous true run; n-true evenly  >    divides nfrags.


---
### DEFUN `ANALYZE-MAKE-REGISTER-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P3a: (make-register-tile T (M N) INIT &key warps) -> a record-of-fragments accumulator tile,  >    each fragment initialized to INIT.  Mints the tile type on demand; rewrites to  >    %construct-struct of make-register-fragment fields.  >    Endeavour 165 (2a): ELEM now reaches the minted tile type and the fragment count.  >    Endeavor 139 (decision A): :warps is a flat topology mask of which warps hold the tile.  For a  >    single participating warp (or no mask) the tile is the full (M/16)x(N/8) fragment set on that  >    warp — the current build.  Distributing across >= 2 participating warps (the occupancy lever)  >    is sub-step 2.


---
### DEFVAR `*210-PAIRS-ONLY*`

  > Endeavour 210 (D-210-7).  T while a wgmma (store-tile D C (BTY BTX)) whose C is declared  >    (even-columns C) is analyzed (bound by the analyze-store-tile-mma wrapper):  >    %wgmma-store-rewrite-origin then emits only its packed arm.


---
### DEFUN `%210-EVEN-COLUMNS-NAMES`
- **Args**: `(DECLARATIONS)`

  > Endeavour 210 (D-210-7).  The parameter symbols named by every (even-columns P ...) in DECLARATIONS.


---
### DEFUN `%210-PAIRS-ONLY-DEST-P`
- **Args**: `(DEST CONTEXT LOCATION)`

  > Endeavour 210 (D-210-7).  T when the store destination DEST is declared (even-columns DEST) in the  >    kernel being compiled.  The declaration is VALIDATED here: DEST must be a kernel matrix parameter of  >    a type declared :align :compact with :contiguous-term :row-major (the default), else an error --  >    only then does an even column count make every (even column, column + 1) pair one aligned word.


---
### DEFUN `ANALYZE-STORE-TILE-MMA-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > store-tile overload: register-tile (mma.sync) OR wgmma-accumulator (Endeavor 140) OR delegate.  >    Endeavour 196: the source may be (to-half TILE) / (to-bfloat16 TILE) for either accumulator kind.  >    (An exploded register tile never reaches here -- %explode-rewrite-body-form handles it -- so the  >    register-tile branch below is the un-exploded path.)  >   >    Endeavour 210: analyze-store-tile-mma (below) binds *210-pairs-only* around this.


---
### DEFUN `ANALYZE-STORE-TILE-MMA`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > store-tile overload: register-tile (mma.sync) OR wgmma-accumulator (Endeavor 140) OR delegate.  >    See the original (src/mma.lisp).  >    Endeavour 210 (D-210-7): a grid-origin (store-tile D C (BTY BTX)) whose C is declared  >    (even-columns C) is analyzed with *210-pairs-only* bound, so a wgmma D stores with the packed arm  >    alone (no %pair-ok-p fallback).


---
### DEFUN `%CHECK-MMA-SHAPE`
- **Args**: `(MMA-SHAPE LOCATION)`

  > Validate the (M N K) MMA shape: an int triple, and — if a hardware profile is active —  >    a member of its :mma-shapes (the vendor's supported shape, e.g. Intel (8 16 8)); with  >    NO profile, require the tf32 NVIDIA default (16 8 8).  >   >    Endeavour 165: a profile entry may be TYPED — `(ELEM M N K)`, a 4-list — so membership is  >    tested against each entry's DIMS via %mma-shape-entry-dims rather than against the entry  >    itself.  Untyped 3-lists compare exactly as before.


---
### DEFUN `%CHECK-INT-MMA-K`
- **Args**: `(MMA-SHAPE A ENV CONTEXT LOCATION)`

  > Refuses an int8 multiply at a K meant for another width.  (8 16 8) is a legal shape, but for tf32, so  >    the profile check passes it, while the operands load at K=32.  That compiled silently.  >   >    Endeavour 207: on NVIDIA the only int8 sync shape is (16 8 32) -- mma.sync m16n8k32.


---
### DEFUN `%CHECK-INT-TILE-K`
- **Args**: `(SHAPE ELEM)`

  > Refuses a via-tile multiply into an integer tile at a K meant for another width.  (8 16 8) is a legal  >    shape, but for tf32, while integer operands load at K=32.  A let-bound tile is rewritten here,  >    before analysis, so this is the check real kernels reach; %check-int-mma-k covers the analyzed form.  >   >    Endeavour 207: on NVIDIA an int tile is the s32 accumulator of mma.sync (16 8 32), the only shape.


---
### DEFUN `ANALYZE-MMA-ACCUMULATE-VIA-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P3b-1: (mma-accumulate-via-tile (M N K) C-TILE A B) — walk the register C-tile in  >    16x8 fragments and accumulate ONE K-step (K = the shape's K) into each, set!-ing the  >    accumulated tile back.  Bodyless (no accum-op / epilogue yet).


---
### DEFUN `%HEAD-NAME-EQ`
- **Args**: `(HEAD NAME)`

  > T if HEAD is a symbol whose name is NAME (package-insensitive).


---
### DEFUN `%REGISTER-TILE-INIT-FORM-P`
- **Args**: `(FORM)`

  > T if FORM is a (make-register-tile T (M N) INIT &key warps) constructor.


---
### DEFUN `%REGISTER-TILE-RING-INIT-FORM-P`
- **Args**: `(FORM)`

  > T if FORM is a (make-register-tile-ring T (M N) &key ring-count operand) constructor (Endeavor 142).  >    Distinct from make-register-tile: NO positional INIT (ring slots are load-targets), keys start at 4th.


---
### DEFUN `%RESOLVE-TILE-REF`
- **Args**: `(REF TILES)`

  > Endeavor 142: resolve a tile operand REF to a per-slot tiles entry (V m n syms n-true first-true  >    operand).  REF is either a bare exploded register-tile symbol, or (ring-get RING SLOT) with a  >    COMPILE-TIME integer SLOT into a register-tile-RING (a ring entry is (RSYM :ring m n slot-syms-list  >    operand)).  The GRF cannot be runtime-indexed, so a register ring-get with a non-constant slot is a  >    hard error here — the Phase-C pipeline supplies static slots by unrolling / phase-flip.  Returns NIL  >    if REF names no exploded register tile/ring (a normal scratch operand).


---
### DEFUN `%FRAG-MN`
- **Args**: `(&OPTIONAL (ELEM 'FLOAT))`

  > Per-fragment (M . N) for register-tile decomposition: the active profile's mma-shape (M N) on  >    :spirv, else the NVIDIA accumulator geometry for ELEM.  >   >    Endeavour 165 (2b-i): takes ELEM and defers to %acc-frag-mn on the NVIDIA path instead of  >    answering a flat 16x8 for everything.  ELEM defaults to FLOAT, so a caller that has not been  >    taught to thread it keeps the pre-165 answer -- which is what makes this step inert.


---
### DEFUN `%FRAG-MN-FOR-OPERAND`
- **Args**: `(OPERAND &OPTIONAL ELEM)`

  > Endeavor 142 — per-fragment (rows . cols) for a register-tile of :operand (a|b|acc).  From the  >    active profile's mma-shape (sm sn sk): A = sm x sk (Use 0), B = sk x sn (Use 1),  >    Acc = sm x sn (Use 2) — matching load-fragment-a/b and make-register-fragment.  >   >    Endeavour 155: ELEM selects the shape, because K depends on the element width.  >   >    Endeavour 165 (2b-ii): the NVIDIA branch stops answering a flat 16x8.  The accumulator defers  >    to %acc-frag-mn, the single source of truth; fp64 operands take m8n8k4's own 8x4 / 4x8, from  >    CuTe MMA_Traits<SM80_8x8x4_F64F64F64F64_TN> (ALayout = BLayout = SM80_8x4, one double per  >    lane).  Non-fp64 operands keep 16x8 exactly as before.


---
### DEFUN `%REGISTER-TILE-FRAG-SYMS`
- **Args**: `(VAR COUNT)`

  > COUNT per-fragment variable symbols for tile VAR, interned in VAR's package with a `$F<i>`  >    suffix.  Endeavor 139: COUNT is the PER-WARP fragment count (= nfrags / #participating-warps),  >    so a warp-distributed tile allocates only its share (the register drop that raises occupancy).


---
### DEFPARAMETER `*DEFAULT-MAX-REGISTERS-PER-THREAD*`

  > Fallback per-thread register budget for the register-tile fit-check when no  >    hardware profile pins :max-registers-per-thread.  255 = NVIDIA architectural max.


---
### DEFUN `%QINT-NARROWING-TARGET`
- **Args**: `(OP)`

  > The def-qint base type behind the operator symbol TO-NAME, or NIL.


---
### DEFUN `%196-PEEL-STORE-CONVERSION`
- **Args**: `(SRC)`

  > Endeavour 196.  If SRC is (to-half X) or (to-bfloat16 X), return (values X CONVERT-SYMBOL);  >    otherwise (values SRC NIL).  Only these two narrowing conversions are peeled: they are the two a  >    16-bit MMA needs on the way out (f32 accumulator -> fp16 / bf16 output).  Anything else is left  >    for the ordinary analysis, which refuses a conversion of a whole accumulator.  >    Endeavour 205: (to-q X M) peels too, and CONVERT is then the list (%to-q-narrow Q M).  A SPIR-V  >    store is one whole fragment with no per-element step, so that is refused here.


---
### DEFUN `%196-WRAP-CONVERSION`
- **Args**: `(CONVERT FORM)`

  > Endeavour 196.  (CONVERT FORM) when CONVERT is non-NIL, else FORM unchanged.  >    Endeavour 205: a list CONVERT, (%to-q-narrow Q M), wraps as (%to-q-narrow Q FORM M).


---
### DEFUN `%196-CONVERT-STORE-FRAGMENT-SOURCES`
- **Args**: `(FORM CONVERT)`

  > Endeavour 196.  Wrap the FRAG argument of every (store-fragment FRAG ...) in FORM with  >    (CONVERT FRAG).  Applied to %emit-per-frag-store's expansion, which is the only producer of  >    store-fragment forms there, so the per-fragment store logic (static arms, 2-D warp grid) is  >    reused untouched rather than copied with a conversion parameter threaded through it.


---
### DEFUN `%196-REFUSE-CONVERTED-NON-ACCUMULATOR`
- **Args**: `(OP CONVERT SRC-TYPE LOCATION)`

  > Endeavour 196.  (store-tile (to-half X) ...) where X is not an MMA accumulator: refuse here,  >    naming the rule, rather than let the generic store analyze (to-half X) as a scalar cast of a  >    whole tile (which fails later with an unrelated message).


---
### DEFVAR `*196-TILE-WARP-SHARES*`

  > Endeavour 196.  ((M N ELEM N-TRUE) ...) for the register tiles of the LET being exploded, so the fit  >    check can charge a :warps-distributed tile per warp.  Bound by the %explode-register-tiles wrapper.


---
### DEFUN `%196-TILE-WARP-SHARES`
- **Args**: `(BINDINGS LOCATION)`

  > Endeavour 196.  For each (V (make-register-tile ELEM (M N) INIT ... :warps MASK)) binding, (M N ELEM  >    N-TRUE); N-TRUE is 1 without :warps.


---
### DEFUN `%REGISTER-TILE-FIT-CHECK`
- **Args**: `(M N LOCATION &OPTIONAL (ELEM 'FLOAT))`

  > F1 register FIT-CHECK — NVIDIA per-thread register model only.  On :spirv the tile is opaque  >    cooperative matrices (the driver owns register residency), so SKIP — Intel GRF accounting is  >    separate (Phase 4).  Else: (M/fr)x(N/fc) accumulator fragments x regs-per-fragment <=  >    :max-registers-per-thread.  >   >    Endeavor 144 (D4): reads the budget through %hp-registers-per-thread-default, since  >    :max-registers-per-thread may be a scalar OR a list of selectable modes.  >   >    Endeavour 165 (BUG 058): also refuses a tile too SMALL to hold one fragment.  A tile that  >    overflows the register budget and a tile that holds nothing are the same kind of mistake and  >    are named by the same function, at compile time, rather than discovered as a spill or as an  >    empty kernel.  >   >    Endeavour 165 (2b-i): takes ELEM so both bounds use the element type's own fragment geometry.  >    Inert while %acc-frag-mn answers 16x8 for everything.  >   >    Endeavour 196 (D-196-10): a tile distributed over N-TRUE warps (:warps) costs each thread  >    ceil(fragments / N-TRUE) fragments -- the share it actually allocates -- looked up in  >    *196-tile-warp-shares* by (M N ELEM).  >   >    Endeavour 207: ELEM may be a type accessor such as (accum q-a); it and the share entries are  >    compared after %canonical-elem.


---
### DEFUN `%SUBST-ACCUM`
- **Args**: `(FORM BINDING-SYM FRAG-VAR ACC-SET)`

  > F3: substitute a mma-accumulate-via-tile body per fragment — the accum-binding symbol  >    BINDING-SYM -> FRAG-VAR, and any (accum-op …) call -> ACC-SET (that fragment's  >    accumulate set!).  Walks FORM structurally (cons-cell recursion, so dotted/improper  >    tails are preserved).


---
### DEFUN `%EMIT-FRAG-LOOP-DISTRIBUTED`
- **Args**: `(SYMS N-FRAGS FIRST-TRUE N-TRUE PER-FRAG-FN)`

  > Endeavor 139 step-4 perf: emit a COMPILE-TIME-STATIC per-warp switch (was a runtime  >    fragment-index loop).  wp = warp-position is runtime, so branch on it once via a `<`-cascade  >    (the role-branch pattern, last warp = bare else since wp is gated into [0,n-true)); inside each  >    arm the fragment (mi nj) fold to integer LITERALS so the SMEM operand loads get static addresses  >    and ptxas can CSE them.  PER-FRAG-FN is called with (fv mi nj) where mi/nj are INTEGERS (same  >    contract as the n-true=1 static path).


---
### DEFUN `%EMIT-PER-FRAG-ACCUMULATE`
- **Args**: `(A B ENTRY TILES &OPTIONAL ACCUM-BINDING BODY SHAPE)`

  > Per-fragment expansion of mma-accumulate-via-tile.  Endeavor 139 step-4: distributed path is a  >    static per-warp switch (n-true threaded to %emit-frag-loop-distributed).  Endeavor 142: when A/B  >    are register-tiles (present in TILES, pre-loaded via load-tile), the operand is read from its  >    pre-loaded fragment var instead of load-fragment-a/b.  >   >    Endeavor 145 P3a: the staged operands may span SEVERAL native K-steps (Kt / K_n, compile-time)  >    and every one of them now fires.  Previously only K-index 0 was emitted and any surplus staged  >    data was silently dropped.  For the F3 body/accum-op API this means (accum-op) fires the  >    fragment's WHOLE contraction — all of its K-steps — which keeps the promise that the body  >    controls WHEN a fragment accumulates, not how its contraction is chopped up.


---
### DEFUN `%EMIT-PER-FRAG-STORE`
- **Args**: `(DEST TILE-ID ENTRY)`

  > Per-fragment expansion of (store-tile V DEST (BTY BTX)).  >   >    Endeavour 155 Step 3: RUNTIME-ADDRESSED distributed store.  >   >    139 step-4 made this a static per-warp switch, which is right at 2-3 warps and catastrophic at  >    32.  Each arm stores to a DIFFERENT global address, so unlike the MMA walk -- whose arms became  >    identical once operands were warp-sliced, and collapsed -- every arm survives:  >   >        tile          instrs   MulAdd   stores  >        32x64  nw=1     1001       16       16  >        128x128 nw=8    2025       16      121  >        256x256 nw=32   5168       16      481     <- 32 arms x 16 fragments  >   >    481 static stores for 16 dynamic ones, and 5168 instructions against SYCL-TLA's 2219 for the  >    same geometry.  >   >    With the 2-D warp grid the address is REGULAR, so one arm suffices:  >   >        mi = wm*mp + (l / np)      wm = wp / gn      (runtime)  >        nj = wn*np + (l mod np)    wn = wp mod gn    (runtime)  >   >    l/np and l mod np are compile-time per fragment; only wm and wn are runtime, and they are two  >    scalar ops shared by every fragment.  The static path is kept for the no-grid case, where the  >    arms are few and literal addresses are preferable.


---
### DEFPARAMETER `*WGMMA-ACC-OCCUPANCY-WARN-FRACTION*`

  > Endeavor 144 Phase 2: warn when a wgmma accumulator alone occupies at least this  >    fraction of the per-thread register budget.  At 1/2, an m64n256 accumulator (128 of  >    255 registers) warns and an m64n128 (64) does not — so the advisory fires precisely on  >    the tile widths where occupancy, not fit, is the binding constraint.


---
### DEFUN `%WGMMA-ACC-FIT-CHECK`
- **Args**: `(M N LOCATION)`

  > Endeavor 144 Phase 2: register accounting for a wgmma (M N) warpgroup accumulator.  >   >    A wgmma D accumulator holds N/2 flat f32 registers PER THREAD across the 128-thread  >    warpgroup (the wgmma D thread->element mapping).  Errors when that alone exceeds the  >    per-thread budget (the active profile's :max-registers-per-thread, else  >    *default-max-registers-per-thread*); warns when it consumes at least  >    *wgmma-acc-occupancy-warn-fraction* of it.  >   >    Deliberately accounts for the ACCUMULATOR ONLY — operand fragments, addressing, and  >    whatever ptxas adds ride on top, so the real per-thread count is strictly higher.  Like  >    %register-tile-fit-check, this checks what the developer explicitly reserved.


---
### DEFVAR `*SPV-REGISTER-DEMAND*`

  > Endeavor 144 Phase 4: (kernel-name . source-location) -> fragment ELEMENT count, for  >    the SPV/Intel GRF model.  Keyed per source site and assigned (not incremented) so  >    multipass re-analysis is idempotent.  Summed per kernel by %spv-kernel-register-demand.


---
### DEFVAR `*KERNEL-REGISTER-MODE*`

  > Endeavor 144 Phase 4: kernel-name -> the selected per-thread register allocation (an  >    element of the profile's :max-registers-per-thread modes).  Written by  >    %spv-decide-register-mode and carried to the hoist via the metacrisp so the L0  >    launcher can ask IGC for that allocation (-ze-opt-large-register-file).


---
### DEFPARAMETER `*SPV-GRF-REGISTER-BYTES*`

  > Bytes per architectural GRF register on Intel Xe/Xe2.  A BACKEND fact, deliberately  >    NOT a hardware-profile key: the profile counts registers, the target defines their  >    width (4 B on NVIDIA, 32 B here).  See Endeavor 144 decision D4.


---
### DEFUN `%SPV-NOTE-REGISTER-FRAGMENT`
- **Args**: `(ROWS COLS CONTEXT LOCATION &OPTIONAL (ELEM 'FLOAT))`

  > Endeavor 144 Phase 4: record one register FRAGMENT's BYTE demand against the kernel being  >    compiled, for the Intel GRF model.  No-op off the SPV backend or without a current function.  >    Assigned per (kernel . location) so re-analysis is idempotent.  >   >    Endeavour 155: stores BYTES rather than elements, because element count alone cannot answer  >    the question the model asks once tiles are no longer all float32.  ELEM defaults to FLOAT so  >    any caller not yet passing a type keeps its previous accounting exactly.  >   >    Only ALLOCATIONS reach here — see the :tally nil guard in analyze-make-register-fragment  >    for why re-initializing an existing fragment must not be counted.


---
### DEFUN `%EMIT-PER-FRAG-FILL`
- **Args**: `(ENTRY VAL)`

  > Per-fragment expansion of (fill-tile V VAL) for a register tile: reset every fragment  >    of V to a fragment-of-VAL (matching make-register-tile's own 16x8 fragment init).  >   >    Endeavor 144 Phase 4: tagged :tally nil.  These forms RE-INITIALIZE fragments the tile  >    already owns — a set! of an existing register, not a new allocation — so counting them  >    in the GRF demand model would inflate a tile's cost purely for having been filled.


---
### DEFUN `%SPV-KERNEL-REGISTER-DEMAND`
- **Args**: `(KERNEL-NAME)`

  > Endeavor 144 Phase 4: (values GRF-REGISTERS BYTES) demanded per thread by KERNEL-NAME's  >    register tiles / rings, or (values 0 0) if it has none.  >   >    Endeavour 155: the tally now holds BYTES (see %spv-note-register-fragment), so the element  >    width is a property of each fragment's type rather than a constant 4 applied to everything.  >    The second value changed meaning from ELEMENTS to BYTES; %spv-decide-register-mode's warning  >    was updated to match.


---
### DEFUN `%EMIT-PER-FRAG-BLOCK-LOAD`
- **Args**: `(SRC ENTRY COORDS)`

  > Dispatches to %emit-per-frag-block-load-impl on the active lowering.  Kept as a plain function with its  >    original signature so no call site changes.


---
### DEFUN `%REGISTER-RING-REF-P`
- **Args**: `(FORM TILES)`

  > T if FORM is (ring-get RING ...) naming a REGISTER ring (a :ring entry) in TILES.


---
### DEFUN `%BODY-REFS-REGISTER-RING-P`
- **Args**: `(FORM TILES)`

  > T if FORM contains any register-ring ring-get anywhere in its tree.


---
### DEFUN `%COLLECT-REGISTER-RING-COUNTS`
- **Args**: `(FORM TILES)`

  > List the :ring-counts of every register ring ring-getted in FORM (ring entry = (RSYM :ring m n  >    slot-syms-list operand); (fifth entry) is the slot-syms-list, whose length is the ring-count).


---
### DEFUN `%FOLD-STATIC-SLOT`
- **Args**: `(EXPR LOOP-VAR J)`

  > Evaluate a register-ring SLOT EXPR to a compile-time integer with LOOP-VAR bound to J.  Supports  >    integer literals, LOOP-VAR, (+ - * a b), (mod a b), and (to-ulong/to-int x) (identity).  Errors if  >    EXPR does not fold — a register-ring slot MUST be static (the GRF is not runtime-indexable).


---
### DEFUN `%SUBST-LOOP-BODY-COPY`
- **Args**: `(FORM LOOP-VAR J TILES)`

  > Copy J of a register-ring loop body: register-ring ring-get SLOTS fold to the static literal  >    (%fold-static-slot with LOOP-VAR:=J); every OTHER LOOP-VAR use becomes the absolute block  >    (+ LOOP-VAR (to-ulong J)).  J=0 leaves data coords as bare LOOP-VAR.


---
### DEFUN `%UNROLL-REGISTER-RING-LOOPS`
- **Args**: `(FORM TILES)`

  > Source->source: unroll any (dotimes (KVAR LIMIT) BODY...) whose BODY ring-gets a REGISTER ring by  >    that ring's :ring-count RC — KVAR steps by RC and RC body-copies run per step (copy j: absolute block  >    KVAR+j, slot j).  v1: the loop must be written stride-1 (we set the stride), all register rings in it  >    must share RC, and LIMIT is assumed divisible by RC (K is a multiple of the tile-K).


---
### DEFUN `%EXPLODE-REWRITE-BODY-FORM-BASE`
- **Args**: `(FORM TILES)`

  > Recursively rewrite body FORM: replace via-tile / store-tile / fill-tile / load-tile /  >    map-elements! / %map-elements-vjp! references to any exploded tile in TILES with  >    per-fragment progns; otherwise recurse structurally.  >   >    Endeavour 196: %explode-rewrite-body-form (below) handles a converted store-tile source.


---
### DEFUN `%210-MAP-STORE-FRAGMENT-SOURCES`
- **Args**: `(FORM FN-FORM)`

  > Endeavour 210.  FORM (a per-fragment store expansion) with every (store-fragment FRAG . REST) made  >    (let ((tmp FRAG)) (map-elements! tmp FN-FORM) (store-fragment tmp . REST)): each fragment is copied,  >    mapped and stored, and the tile itself is not changed.  Mirrors %196-convert-store-fragment-sources,  >    which then wraps the copies in the conversion.


---
### DEFUN `%EXPLODE-REWRITE-BODY-FORM`
- **Args**: `(FORM TILES)`

  > Endeavour 196 wrapper: (store-tile (to-half V) DEST (BTY BTX)) on an exploded register tile V  >    expands exactly as (store-tile V DEST ...) does, with every emitted store-fragment's FRAG wrapped  >    in the conversion.  Every other form goes to %explode-rewrite-body-form-base, which recurses back  >    through this name.  >    Endeavour 210 (F-210-1): (store-tile [CONV] V DEST (BTY BTX) :transformF #'F) on an exploded tile  >    expands the same way with each fragment copied and mapped first (%210-map-store-fragment-sources);  >    any other option on it is refused (it used to surface as "Unknown variable V").


---
### DEFUN `%EXPLODE-REGISTER-TILES-BASE`
- **Args**: `(LET-EXPR &OPTIONAL LOCATION CONTEXT)`

  > Source->source: explode any (V (make-register-tile T (M N) INIT &key warps)) binding in  >    LET-EXPR into per-fragment (V$Fi (make-register-fragment 16 8 INIT)) bindings, and rewrite the  >    body's via-tile/store-tile/fill-tile references to V into per-fragment progns.  Runs the register  >    FIT-CHECK per tile.  A no-op (returns LET-EXPR unchanged) when no register-tile binding is present.  >    Endeavor 139 (decision A): :warps distributes the tile across its participating warps — each warp  >    allocates only nfrags/#true fragments (the entry carries n-true/first-true for the emit functions  >    to reconstruct each warp's logical fragment range).  >    Endeavor 145 P3a: also publishes the LET's SLM scratch-tile shapes in *mma-scratch-tile-dims* so  >    the accumulate expansion can walk K within a staged tile.  >   >    Endeavour 196: %explode-register-tiles (below) publishes each tile's warp share around it.


---
### DEFUN `%EXPLODE-REGISTER-TILES`
- **Args**: `(LET-EXPR &OPTIONAL LOCATION CONTEXT)`

  > Endeavour 196 wrapper: publishes each register tile's warp share for %register-tile-fit-check, then  >    runs the original.


---
### DEFUN `ANALYZE-INNER-DIMENSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (inner-dimension A B) -> the contraction extent K (A is M×K row-major, so K is A's  >    inner/column extent = extents[1]).  Rewrites to (~ (extents~ A) 1).


---
### DEFUN `ANALYZE-OUTER-DIMENSIONS-EXPRESSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (outer-dimensions A B) => M N.  M = A's outer/row extent (~ (extents~ A) 0);  >    N = B's outer/col extent (~ (extents~ B) 1).  Produces a semantic-values 2-value node.


---
### DEFUN `%MMTS-HEAD-P`
- **Args**: `(FORM)`

  > T if FORM is a matrix-multiply-tile-stride call.


---
### DEFUN `%MMTS-REGISTER-DIMS-MAP`
- **Args**: `(BINDINGS)`

  > Alist var -> ((M N) INIT) for each register-tile binding in a let's BINDINGS.  >    BUG 036: now carries the declared INIT as well as the dims, so the lowering can reset each  >    output tile to the value the user actually asked for.


---
### DEFUN `%EXPAND-MMTS-REGISTER-IN-FORM`
- **Args**: `(FORM REG-MAP LOCATION)`

  > Rewrite matrix-multiply-tile-stride forms whose C-tile is a register tile (in REG-MAP)  >    to their tile-stride + K-loop lowering with a compile-time (M N) size-list tile-spec,  >    so the generated store-tile/mma are visible to the register-tile SROA explosion.  >    BUG 036: forwards the tile's declared INIT as the per-output-tile reset value.


---
### DEFUN `%EXPAND-MATMUL-TILE-STRIDE-REGISTER-FORMS`
- **Args**: `(LET-EXPR LOCATION)`

  > If LET-EXPR binds register tiles, pre-lower the matrix-multiply-tile-stride forms in its  >    body that target them (endeavor 135).  No-op when no register tile is bound.


---
### DEFUN `%QINT-TYPE-DISPLAY`
- **Args**: `(TY)`

  > TY as an author writes it: (accum T) for a qint's own accumulator, else its name.


---
### DEFUN `%CHECK-MMA-QINT-ROLES`
- **Args**: `(A B C LOCATION)`

  > Refuses an MMA whose quantized operands A, B do not accumulate into C (all SOURCE element types,  >    possibly accessor forms).  See the endeavour 207 follow-up header above for the rule.  Plain  >    operands are untyped and accepted into any accumulator.


---
### DEFUN `%QINT-MMA-BINDING-ELEMS`
- **Args**: `(BINDINGS)`

  > Alist (SYM . SOURCE-ELEM) for BINDINGS.  A tile / scratch / wgmma-accumulator constructor gives  >    its element type; any other binding maps to NIL, so it SHADOWS an outer name as unknown.  >    Endeavour 208: tcgen05 accumulators and accumulator rings too.


---
### DEFUN `%QINT-MMA-ELEM-OF-TYPE`
- **Args**: `(TYPE)`

  > The element type of a register tile, wgmma accumulator or tensor TYPE, or NIL.


---
### DEFUN `%QINT-MMA-SRC-ELEM`
- **Args**: `(FORM LEX ENV)`

  > The SOURCE element type of an MMA operand or accumulator FORM: a symbol, or (ring-get SYM I).  >    LEX (from enclosing LET bindings) wins over ENV.  NIL when it cannot be known here.


---
### DEFUN `%QINT-MMA-WALK`
- **Args**: `(FORM LEX ENV LOCATION)`

  > Walks FORM applying %check-mma-qint-roles to every mma-accumulate-via-tile, wgmma-accumulate and  >    wgmma-accumulate-via-tile, extending LEX through nested LETs.  A check runs only when A, B and C  >    are all known.  >    Endeavour 208: tcgen05-accumulate-via-tile too (D A B at the same positions).


---
### DEFUN `%217-SWIZZLE-SHIFT`
- **Args**: `(PITCH-BYTES TILE-BYTES)`

  > Endeavour 217.  The swizzle shift S for a shared-memory tile whose rows are PITCH-BYTES apart and whose  >    whole extent is TILE-BYTES, or NIL when the tile is not swizzled.  >   >    The swizzle (see %217-swizzle-offset) XORs bits 4-6 of a byte offset with bits S..S+2, so it permutes  >    the 16-byte chunks inside every aligned 2^(S+3)-byte block.  S = max(7, log2 PITCH): from S up, the  >    offset bits count rows (or groups of rows sharing a 128-byte line), so the 8 rows an ldmatrix phase  >    reads land in 8 different 16-byte bank groups.  Requires a power-of-two PITCH of at least 32 bytes (a  >    16-byte pitch already puts 8 rows in 8 groups) and a tile that is a whole number of blocks, so the map  >    is a bijection of the tile onto itself.


---
### DEFUN `%217-SWIZZLE-OFFSET`
- **Args**: `(OFF S)`

  > Endeavour 217.  Byte offset OFF (from the tile / ring-slot base) under the swizzle with shift S:  >    OFF xor (((OFF >> S) & 7) << 4).  Only bits 4-6 change, so a 16-byte chunk stays whole and aligned.  >    The compile-time twin of the IR %217-swizzle-ptr emits; the unit spec checks its claims.


---
### DEFUN `%217-TILE-REF-NAME`
- **Args**: `(FORM NAMES)`

  > Endeavour 217.  The swizzled name FORM refers to -- FORM is a name in NAMES, or (ring-get NAME i) of  >    one -- or NIL.


---
### DEFUN `%217-FORM-SHIFT`
- **Args**: `(FORM)`

  > Endeavour 217.  S when FORM addresses a swizzled tile in the current scope, else NIL.


---
### DEFUN `%217-BINDING-SHIFT`
- **Args**: `(BINDING)`

  > Endeavour 217.  S for a (V (make-scratch-matrix[-ring] ELEM (ROWS COLS) ...)) BINDING whose tile the  >    rule can swizzle, or NIL with the reason as a second value.


---
### DEFUN `%217-BLOCK-BARRIER-NAMES`
- **Args**: `(BINDINGS)`

  > Endeavour 217.  Names bound in BINDINGS to a :block / :cluster (TMA) barrier or barrier ring.


---
### DEFUN `%217-SCAN-USES`
- **Args**: `(FORM REFS TMA-BARRIERS)`

  > Endeavour 217.  Walk FORM for the uses of the tile REFS (its name plus LET aliases).  Returns  >    (values READER-P REFUSAL): READER-P when an mma-accumulate-via-tile takes the tile as an operand;  >    REFUSAL a string naming the first use outside the whitelist --  >      (~ / aref TILE i..)                      element access: the aref path swizzles  >      (load-tile[-at] SRC TILE ..)             unless its barrier is :block (TMA writes the plain layout)  >      (store-tile[-at] TILE DST ..)            unless :via (TMA store)  >      (mma-accumulate-via-tile SHAPE C A B ..) the reader (ldmatrix) -- and (load-fragment-a/b TILE (i j) ..),  >                                               what the register-tile explosion has turned it into  >      (extents~ / strides~ TILE ..)            struct fields, no addressing  >      (let ((ALIAS TILE)) ..)                  the alias joins REFS  >    and (ring-get TILE i) in any of those TILE positions.  Anything else (a function call, a view, a  >    transpose, a whole-tile set!, a shadowing rebinding) refuses: the tile stays plain.


---
### DEFUN `%217-LET-SWIZZLE-DECISIONS`
- **Args**: `(LET-EXPR)`

  > Endeavour 217.  ((SYM . S) ...) for the scratch bindings of LET-EXPR whose tiles are XOR-swizzled  >    (see the header and swizzle.md), every decision and refusal logged.


---
### DEFUN `%217-SWIZZLE-GEP`
- **Args**: `(BUILDER BASE OFF-BYTES S)`

  > Endeavour 217.  BASE + swizzle(OFF-BYTES) as an i8 GEP: OFF xor (((OFF >> S) & 7) << 4), OFF-BYTES an  >    i64 byte offset from the tile / ring-slot base.  The IR twin of %217-swizzle-offset.


---
### DEFUN `ANALYZE-LET-WITH-TILE-EXPLOSION`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > let/let* analyzer wrapper: pre-lower register-tile matrix-multiply-tile-stride (endeavor 135),  >    then explode register-tile bindings into per-fragment mutable variables (register residency,  >    Endeavor 132), then defer to the normal let analysis.  >   >    Endeavour 161: publishes this LET's compile-time SLM scratch-tile shapes for the duration of  >    the body analysis, so operand-shape checks in the expression analyzers can see them.  >   >    Endeavour 207: first checks the qint roles of every MMA in the LET (%qint-mma-walk), while the  >    source element types are still visible.  >   >    Endeavour 217: decides which of this LET's scratch tiles are XOR-swizzled and publishes them in  >    *217-swizzled-names* for the body (%217-let-swizzle-decisions).


---
### DEFPARAMETER `*199-STAGE-BYTES-PER-WARP*`

  > Endeavour 199.  Staging shared memory per warp: two 16-row x 64-column 16-bit boxes (2 KB each).


---
### DEFPARAMETER `*199-STORE-BOX*`

  > Endeavour 199.  The TMA store box (rows cols): one warp's 16 rows x 64 16-bit columns = 128 bytes  >    wide, the most a SWIZZLE_128B box may be.


---
### DEFUN `%199-STAGE-NAME`
- **Args**: `(FN)`

  > Endeavour 199.  The implicit-arg name of FN's TMA-store staging buffer.


---
### DEFUN `%199-DESCRIPTOR-NAME`
- **Args**: `(DEST FN)`

  > Endeavour 199.  DEST's CUtensorMap descriptor in FN -- the name %tma-lookup-descriptor-ptr rebuilds.


---
### DEFUN `%199-TYPE-SYMBOL`
- **Args**: `(NAME)`

  > Endeavour 199.  The Crisp type symbol NAME ("HALF", "BFLOAT16") as Crisp source spells it.


---
### DEFUN `%199-CONVERT-ELEMENT`
- **Args**: `(CONVERT)`

  > Endeavour 199.  The 16-bit element type a peeled conversion (TO-HALF / TO-BFLOAT16) produces.


---
### DEFUN `%199-VIA-TMA-P`
- **Args**: `(KEYS)`

  > Endeavour 199.  T when the option plist KEYS says :via :tma.


---
### DEFUN `%199-ANALYZE-TMA-STORE`
- **Args**: `(EXPR SRC CONVERT ENV CONTEXT LOCATION)`

  > Endeavour 199.  (store-tile-at (CONVERT SRC) DEST (ROW COL) :via :tma) -> semantic-wgmma-tma-store.  >    Refused with a message naming the rule: a non-PTX target, a source that is not a wgmma accumulator,  >    no 16-bit conversion (stmatrix moves 16-bit elements), N not a multiple of 64 (one 128-byte box),  >    a destination that is not a symbol or whose element type is not the conversion's, no compile-time  >    local-size (the staging buffer is sized from it), or no pass-1 registration (single-pass, helper).


---
### DEFUN `ANALYZE-STORE-TILE-AT-MMA`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > store-tile-at overload: wgmma-accumulator at an absolute (ROW COL) origin, OR delegate to the  >    ordinary cooperative store-tile-at path.  >   >    ENDEAVOUR 154.  %wgmma-store-rewrite computes its row base as `bty * 64`, the wgmma  >    instruction's fixed M, which silently bakes in ONE WARPGROUP: with a second consumer warpgroup  >    the row base is unchanged and both would write the SAME 64 rows.  A cooperative 128x256 tile  >    (two warpgroups splitting M, sharing one B tile) was therefore not expressible -- store-tile-at  >    looked like the escape hatch but had no wgmma overload and fell through to the cooperative  >    element-loop path.  The two-warpgroup kernel now writes its row offsets explicitly:  >   >      (:consumer0 ... (store-tile-at D C ((* grid-y 128)        (* grid-x 256))))  >      (:consumer1 ... (store-tile-at D C ((+ (* grid-y 128) 64) (* grid-x 256))))  >   >    It does NOT infer the warpgroup count.  Deriving it from the tile-stride tile shape (M/64) was  >    considered and rejected as UNDER-DETERMINED: a 128-row tile served by ONE warpgroup looping over  >    two row halves is a legal kernel the same rule would silently mis-address.  >   >    Dispatches on the SOURCE TYPE before the generic path runs, exactly as analyze-store-tile-mma  >    does -- which also keeps the wgmma store out of %warp-spec-check-block-only, whose  >    workgroup-collective deadlock rationale does not apply to a warpgroup-private accumulator spill  >    (and which store-tile already bypasses for the same reason).  >   >    ENDEAVOUR 196: the source may be (to-half D) / (to-bfloat16 D); the conversion is fused into  >    each element store.  A converted source that is not a wgmma accumulator is refused.  >   >    ENDEAVOUR 199: options after the origin.  :via :tma sends the accumulator through staging shared  >    memory and TMA stores (%199-analyze-tma-store); any other :via value is refused.  Without :via  >    nothing changes.  >   >    Spec: tests/spec/154-nvidia-perf/02-wgmma-store-at-origin.crisp (validate-ptx-wgmma-store-direct)  >          tests/spec/154-nvidia-perf/03-wgmma-two-warpgroups.crisp  (the cooperative kernel)  >          tests/spec/196-matmul-contest/04-wgmma-store-tile-at-to-half.crisp  >          tests/spec/199-tma-store/.


---
### DEFUN `REGISTER-MMA-ANALYZERS`

  > Registers the MMA + wgmma expression analyzers.  >    Endeavor 150: adds MAP-ELEMENTS! and its backward twin %MAP-ELEMENTS-VJP!.  >    Endeavour 154: adds STORE-TILE-AT, so a wgmma accumulator can be stored at an absolute origin  >    (two cooperating consumer warpgroups); non-wgmma sources delegate unchanged.


---
### DEFVAR `*WGMMA-ACC-DIMS*`

  > wgmma accumulator type symbol -> (list M N K).


---
### DEFVAR `*WGMMA-NODE-B-ELEM*`

  > semantic-mma-accumulate node -> B's element type, for the mnemonic of a mixed-sign wgmma.


---
### DEFVAR `*WGMMA-B-ELEM*`

  > B's element type for the wgmma being emitted, bound around %emit-nvvm-wgmma.


---
### DEFUN `%WGMMA-ACC-ELEM`
- **Args**: `(ACC-TYPE)`

  > The integer element of a wgmma accumulator type, or FLOAT.


---
### DEFUN `%WGMMA-STRUCT-OF-REGS`
- **Args**: `(MODULE REG-TY NACC)`

  > The LLVM struct type { REG-TY x NACC } — the wgmma inline-asm result (NACC = N/2 accumulators).


---
### DEFUN `%WGMMA-ACC-TYPE-NAME`
- **Args**: `(N &OPTIONAL (ELEM 'FLOAT))`

  > The minted accumulator record name.  Every float accumulator shares the F32 record, as before.


---
### DEFUN `%WGMMA-ACC-TYPE-P`
- **Args**: `(TYPE-NAME)`

  > T if TYPE-NAME is a minted wgmma accumulator record type.


---
### DEFUN `%ENSURE-WGMMA-ACC-TYPE`
- **Args**: `(N &OPTIONAL (ELEM 'FLOAT))`

  > Mint (once) the wgmma accumulator record -- N/2 flat fields, one per register per thread across the  >    128-thread warpgroup.  Fields are float, or ELEM for an integer accumulator, so a store of a field  >    type-checks against the destination's own element type.  Returns the type symbol.


---
### DEFUN `%WGMMA-SHAPES-OF-PROFILE`

  > The active hardware profile's :wgmma-shapes, or NIL when no profile is active or the active  >    one is silent about warpgroup shapes.  >   >    NIL IS THE COMMON CASE AND MUST STAY CHEAP.  Nine of the eleven wgmma specs in the tree  >    declare no profile at all, as does every benchmark kernel, so 'no declared wgmma shapes' is  >    the path almost every compile takes.  It means the sm_90a instruction constraints apply as a  >    documented fallback -- never that the kernel is rejected.


---
### DEFUN `%CHECK-WGMMA-SHAPE-AGAINST-PROFILE`
- **Args**: `(SHAPE SHAPES LOCATION SWIZZLE ELEM)`

  > CAUSE ONE: a profile DECLARES its warpgroup shapes, so membership in that list is the rule.  >   >    The declared entries are per-slice shapes.  Without :swizzle the kernel's shape must match one  >    outright.  With :swizzle the K is a K-BLOCK spanning several slices, so (M N) must match an  >    entry and K must be a positive multiple of that entry's K -- the same relaxation the sm_90a  >    fallback makes, kept identical so a profile cannot silently change what :swizzle means.


---
### DEFUN `%CHECK-WGMMA-SHAPE-AGAINST-ISA`
- **Args**: `(SHAPE LOCATION SWIZZLE ELEM)`

  > CAUSE TWO: nothing declares warpgroup shapes, so the sm_90a instruction constraints apply.  >   >    THE THREE MESSAGES ARE DELIBERATELY UNCHANGED at their front.  tests/spec/140-wgmma/errors/  >    01, 02 and 03 assert the substrings 'M must be 64', 'multiple of 8' and 'K'; those specs  >    predate hardware profiles and none of them declares one, so this is the branch they take.  >    The trailing sentence naming the fallback is ADDITIVE, which a substring match tolerates.


---
### DEFUN `%CHECK-WGMMA-SHAPE`
- **Args**: `(SHAPE LOCATION &OPTIONAL SWIZZLE ELEM)`

  > Validate a wgmma (M N K) shape, from the hardware profile when one describes this part and  >    from the sm_90a instruction constraints when none does.  >   >    Endeavour 161 gave this the two-branch structure %check-mma-shape has had for the FRAGMENT  >    form since endeavour 132.  wgmma was the last shape check still reasoning only from hardcoded  >    constants, which meant a profile could describe a part accurately and be ignored here.


---
### DEFUN `%PTX-NOTE-REGISTER-DEMAND-KEYED`
- **Args**: `(REGS CONTEXT KEY)`

  > Record REGS 32-bit registers/thread for the kernel being compiled, under KEY.  KEY is the  >    identity of the RESERVATION: a source location where each site is distinct storage  >    (fragments), or a shape where repeated construction means re-initialization (wgmma).


---
### DEFUN `%PTX-NOTE-REGISTER-DEMAND`
- **Args**: `(REGS CONTEXT LOCATION)`

  > Per-SITE reservation (register fragments): each source location is distinct storage.


---
### DEFUN `ANALYZE-MAKE-WGMMA-ACCUMULATOR`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (make-wgmma-accumulator T (64 N) INIT) -> a warpgroup D accumulator record of N/2 fields, each  >    initialized to INIT.  Mints the type on demand; rewrites to %construct-struct.  >   >    Endeavor 144: runs the Phase 2 register accounting, and tallies N/2 registers/thread for the  >    Phase 3 occupancy report — keyed by SHAPE so a per-tile `(set! D (make-wgmma-accumulator ...))`  >    re-initialization is not counted as a second accumulator.  >   >    Endeavour 204: T selects an integer accumulator; any other T is fp32, as before.


---
### DEFUN `%WGMMA-K-PER-SLICE`
- **Args**: `(ELEM)`

  > K covered by ONE wgmma instruction at element type ELEM: 8 at 32 bits, 16 at 16 bits, 32 at 8 bits.  >    All are 32 BYTES of K per slice, which is why the descriptor's kk*32 advance is unchanged.


---
### DEFUN `%WGMMA-OPERAND-MNEMONIC`
- **Args**: `(ELEM)`

  > The <d>.<a>.<b> tail of the wgmma mnemonic for operand element type ELEM.  An integer multiply  >    names A and B separately, because their signs are independent.


---
### DEFUN `ANALYZE-WGMMA-ACCUMULATE-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (wgmma-accumulate D A B [:swizzle MODE :k K]).  a/b -> (~ tile 0 [0]) with one 0 per tile dimension  >    (rank-aware) so codegen's 3rd value is the addrspace(3) base — works for flat VECTOR tiles (scatter)  >    AND MATRIX tiles (swizzle / Step-0 forms), independent of :swizzle.  >   >    Endeavour 160: the per-node *wgmma-node-swizzle* entry gains a third element, the operand  >    element type.  Codegen cannot recover it -- %emit-nvvm-wgmma receives an f32 accumulator type  >    and raw SMEM pointers, with no fragment record to probe -- so it has to be recorded here.  >   >    Endeavour 198: analyze-wgmma-accumulate (below) records :b-major in *wgmma-node-swizzle*.


---
### DEFUN `ANALYZE-WGMMA-ACCUMULATE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (wgmma-accumulate D A B [:swizzle MODE :k K :b-major :mn]) -- see the original.  >    Endeavour 198: the *wgmma-node-swizzle* entry gains a 4th element, B-MAJOR (:k or :mn).


---
### DEFUN `%CHECK-WGMMA-OPERANDS`
- **Args**: `(SHAPE A B LOCATION ELEM SWIZZLE &OPTIONAL (B-MAJOR K))`

  > Refuse a wgmma whose staged A or B tile is not the shape the instruction will read.  >   >    THE RULE.  A is (M K) and B is (N K) -- both K-major.  This is not inferred from which  >    kernels happen to verify; it is what CUTLASS declares for every tf32 GMMA trait in  >    third_party/cutlass/include/cute/atom/mma_traits_sm90_gmma.hpp:  >        FrgTypeA = FrgTypeB = GMMA::smem_desc<GMMA::Major::K>  >        ALayout  = ABLayout<64, 8>      BLayout = ABLayout<64, 8>  >    and the tf32 SS atoms exist ONLY in the _TN form (16 of them, no other suffix) because tf32  >    wgmma carries no transpose immediate.  >   >    ENDEAVOUR 198: at 16 bits B may instead be (K N) -- Major::MN, read with transB=1 -- when the  >    kernel says so with :b-major :mn (B-MAJOR here).  A (K N) B without it is refused with a message  >    naming the keyword; tf32 keeps refusing, because its wgmma has no transpose immediate.  >   >    UNRESOLVABLE EXTENTS ARE NOT AN ERROR.  %mma-operand-extent returns NIL when a tile's shape is  >    not compile-time known, and a wgmma operand is frequently (ring-get RING SLOT).  Refusing on  >    NIL would reject the working pipelined kernels -- chapter 7, sec2_top, sec3, sec4 -- so an  >    unknown extent skips silently, exactly as %mma-k-steps treats its own NIL.  >   >    K IS THE PER-SLICE K, not the K-block: under :swizzle the staged tile spans several slices, so  >    its K extent is the block and only A-vs-B agreement is checkable there.


---
### DEFUN `ANALYZE-WGMMA-ACCUMULATE-VIA-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > (wgmma-accumulate-via-tile (64 N K) D A B [:swizzle :128b] [:b-major :k | :mn]) -> (set! D  >    (wgmma-accumulate D A B :swizzle :128b :k K [:b-major :mn])).  K rule is swizzle- AND  >    element-aware (see %check-wgmma-shape).  >   >    Endeavour 160: the A tile's element type is resolved here and passed to the shape check, so a  >    tf32 kernel asking for K=16 is still refused while a bf16 one is accepted.  >   >    Endeavour 161: the OPERAND SHAPES are checked too.  Order matters -- the shape check runs  >    first, so a kernel that is wrong about both its triple and its tiles still reports the triple,  >    which is what tests/spec/140-wgmma/errors/01-03 assert.  >   >    Endeavour 198: :b-major :mn declares B as (K N), read with transB=1.  It needs a 16-bit element  >    (tf32 wgmma has no transpose), :swizzle :128b (the MN-major descriptor is built for the 128-byte  >    swizzle atom: 64 N x 8 K), and N a multiple of 64 (one atom wide).


---
### DEFUN `%WGMMA-MAKE-DESC`
- **Args**: `(BUILDER BASE-PTR &OPTIONAL SWIZZLE-P (KSLICE-BYTE-OFF 0))`

  > Build the 64-bit wgmma SMEM matrix descriptor.  NO-SWIZZLE (Step 1, scatter/core-matrix): LBO=128B  >    (enc 8), SBO=256B (enc 16), swizzle=0.  128B-SWIZZLE (Step 3, TMA, CUTLASS make_gmma_desc<K>):  >    LBO=16B (enc 1), SBO=1024B (enc 64), swizzle bits=1, base_offset=0; the k-slice ADVANCES the start  >    address by KSLICE-BYTE-OFF (kk*32).  start = ((addr+off)>>4)&0x3FFF at [0:13].


---
### DEFUN `%WGMMA-STRUCT-OF-FLOATS`
- **Args**: `(MODULE NACC)`

  > The LLVM struct type { float x NACC } — the wgmma inline-asm result (NACC = N/2 accumulators).


---
### DEFVAR `*WGMMA-16-TRANS*`

  > (transA transB) immediates for the 16-bit wgmma.  Probe hook -- see the comment above.


---
### DEFUN `%WGMMA-ASM-STRING`
- **Args**: `(NACC N &OPTIONAL ELEM)`

  > wgmma.mma_async.sync.aligned.m64n{N}k{KPS}.<d>.<a>.<b> {$0..$nacc-1}, descA, descB, ...;  >    Accumulator is an OUTPUT plus a tied INPUT, so the two 'l' descriptors are $2*nacc and  >    $2*nacc+1.  tf32 takes three trailing immediates; the 16-bit forms take five, adding  >    transA/transB from *wgmma-16-trans* while that pair is under investigation.  int8 takes one.


---
### DEFUN `%WGMMA-CONSTRAINTS`
- **Args**: `(NACC &OPTIONAL INT-P)`

  > NACC '=f' outputs ('=r' for an integer accumulator), NACC tied inputs (0..nacc-1), 2 'l' descriptor  >    inputs, memory clobber.


---
### DEFUN `%198-WGMMA-MAKE-DESC-MN`
- **Args**: `(BUILDER BASE-PTR KSLICE-BYTE-OFF LBO-BYTES)`

  > Endeavour 198.  The 64-bit SMEM descriptor for an MN-MAJOR 16-bit operand under the 128-byte  >    swizzle (CUTLASS make_gmma_desc<Major::MN>, LayoutType::B128): the canonical layout is  >    ((8 elems x 8, m) , (8 K rows, k)) -- 64 MN elements per 128-byte row, 8 rows per 1024-byte  >    swizzle atom.  LBO = the stride between 64-wide MN atoms = one TMA box (K-block rows x 128 B,  >    LBO-BYTES); SBO = the stride between 8-row K groups = 1024 B; swizzle bits = 1 (128B).  The k16  >    slice advances 16 rows = KSLICE-BYTE-OFF (kk*2048).  start = ((addr+off)>>4)&0x3FFF at [0:13].


---
### DEFUN `%EMIT-WGMMA-MMA-ONLY`
- **Args**: `(BUILDER MODULE D-VAL A-PTR B-PTR ACC-TYPE N SWIZZLE-P KSLICE-OFF
              &OPTIONAL ELEM B-MN-LBO)`

  > Emit ONE m64nNk{8,16,32} wgmma.mma_async and nothing else -- no fence, no commit_group, no  >    wait_group.  Those are GROUP-level operations and belong once around the whole k-slice  >    sequence, not once per slice; see %emit-nvvm-wgmma.  >   >    N/2 accumulators in and out, two shared-memory descriptors, and KSLICE-OFF (kk*32 bytes)  >    advancing the descriptor start address.  ELEM selects the mnemonic; the 32-byte slice stride is  >    the same at every width, which is why the descriptor build is untouched.  Returns the new D.  >   >    Endeavour 198: B-MN-LBO non-NIL means B is MN-major: its descriptor is %198-wgmma-make-desc-mn  >    (LBO = B-MN-LBO bytes), its slice advances 16 rows of 128 bytes (kk*2048 = KSLICE-OFF*64), and  >    the instruction carries transB=1 (*wgmma-16-trans* bound to (0 1)).


---
### DEFUN `%EMIT-NVVM-WGMMA`
- **Args**: `(BUILDER MODULE D-VAL A-PTR B-PTR ACC-TYPE N &OPTIONAL SWIZZLE-P
              (K 8) ELEM (B-MAJOR K))`

  > Emit the wgmma accumulate as ONE GROUP: a fence before the first slice, K/KPS slices, then one  >    commit_group + wait_group.  See the original for why the fence/commit/wait triple is emitted  >    once per GROUP rather than once per slice (endeavour 154, worth 4-11%).  >   >    Endeavour 160: KPS -- the K covered by one instruction -- is 8 at 32 bits and 16 at 16 bits.  >    The per-slice BYTE advance stays kk*32 either way, because a tf32 k8 slice and a bf16 k16 slice  >    occupy the same 32 bytes.  That is why %wgmma-make-desc is untouched by this endeavour.  >   >    Endeavour 198: B-MAJOR :mn passes the MN-major B's LBO -- one TMA box, K rows x 128 bytes -- to  >    every slice (see %emit-wgmma-mma-only).


---
### DEFUN `%WGMMA-STORE-REWRITE-ORIGIN`
- **Args**: `(TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT)`

  > Store the m64xN wgmma accumulator TILE into DEST with its top-left element at  >    (ROW-ORIGIN COL-ORIGIN), both absolute element indices.  >   >    Lane mapping (= wgmma_ref.cu, unchanged): warp w within the warpgroup owns rows  >    [16w, 16w+16); within a warp, lane -> row lane/4 and column pair (lane mod 4)*2; each n8  >    group contributes the standard mma m16n8 C fragment at rows r0 and r0+8.  >   >    Both origins are coerced with TO-INT.  The lane arithmetic is INT throughout (wgw and rlo come  >    from to-int of warp-id / warp-lane), so a ULONG origin -- which is what any tile-stride grid  >    binding produces, e.g. (* grid-y (to-ulong 128)) -- would otherwise fail to type-check with  >    "Cannot operate on ULONG and INT".  The grid-index caller has always passed an INT for the same  >    reason; this makes the absolute spelling accept either.  >   >    ENDEAVOUR 154: emission order is ROW-MAJOR.  The natural loop is j-outer, which interleaves r0  >    and r8 and writes the tile column-strip by column-strip -- 32 passes revisiting the same two  >    rows.  Emitting all of row r0 and then all of row r8 lets each WARP lay down a full contiguous  >    row (4 lanes x 2 floats x n8 groups) before moving on.  Pure reordering: same stores, same  >    values, same addresses.  Measured on an H100 NVL, interleaved, 3 reps: +1.5% at 2048, +0.7% at  >    4096, +0.5% at 1024, neutral at 256/512, nothing regressing.  >   >    ENDEAVOUR 196: optional CONVERT (TO-HALF / TO-BFLOAT16 symbol) wraps every element read, for  >    (store-tile (to-half D) C ...) -- an f32 accumulator stored into a 16-bit matrix.  >   >    ENDEAVOUR 197: each thread's elements come in adjacent column PAIRS (c, c+1), so a pair is one  >    (%store-pair ...) -- a single <2 x T> store -- under ONE (%pair-ok-p ...) test of the thread's  >    first pair.  One test covers them all: every other pair is 8k columns and/or 8 rows away, i.e. a  >    multiple of 2 elements on both axes once the first pair is adjacent (unit last stride) and  >    2-element aligned.  When the test fails (an odd column origin, an unaligned base, a strided last  >    dimension) the original scalar stores run.  H100, 4096x5120x4096 fp16: 304 -> 252 us.  >   >    ENDEAVOUR 210 (F-209-8, D-210-7): under *210-pairs-only* (a store-tile whose DEST is declared  >    (even-columns DEST)) only the packed arm is emitted: the two arms together hold the accumulator and  >    both arms' addresses live (sec3: 164-168 registers vs 96 for the packed arm alone).


---
### DEFUN `%WGMMA-STORE-REWRITE`
- **Args**: `(TILE DEST TILE-ID N &OPTIONAL CONVERT)`

  > Store the m64xN wgmma accumulator TILE to DEST at grid tile-id (BTY BTX).  warp w (within the  >    warpgroup) -> rows [16w,16w+16); per n8 group the standard mma m16n8 C fragment.  (= wgmma_ref.cu.)  >   >    ENDEAVOUR 154: a thin caller of %wgmma-store-rewrite-origin with the TILE-GRID origin  >    (bty*64, btx*N).  Behaviour is unchanged -- deliberately, since addressing a tile by grid index  >    only identifies a 64-row tile when ONE warpgroup owns it.  Two cooperating warpgroups use  >    store-tile-at with explicit origins instead.  >   >    ENDEAVOUR 196: optional CONVERT is passed through (see %wgmma-store-rewrite-origin).


---
### DEFVAR `*WGMMA-NODE-SWIZZLE*`

  > semantic-mma-accumulate node -> (list swizzle-mode k-block) for the wgmma path.


---
### DEFUN `ANALYZE-LOAD-FRAGMENT-ACC`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > P2 (145): (load-fragment-acc SRC (TY TX)) reads a fp32 ACCUMULATOR fragment from the  >    SRC matrix at logical tile (TY TX).  The exact inverse of store-fragment.  >   >    :spirv -> CooperativeMatrixLoadKHR with Use=2 (accumulator), rows/cols from the active  >    profile's shape and layout from the source tensor's :contiguous-term — mirroring  >    analyze-store-fragment so a Load/Store pair always agrees.  >   >    else   -> the NVIDIA per-lane read at the m16n8 fp32 accumulator layout.  With  >    g = lane/4 and t = lane%4 this lane's four registers live at  >      (g, 2t) (g, 2t+1) (g+8, 2t) (g+8, 2t+1)  >    offset by the tile origin (TY*16, TX*8) — byte-for-byte the addresses store-fragment  >    writes, only feeding %construct-struct instead of set!.  >   >    The fragment is tallied against the kernel's register budget exactly as  >    make-register-fragment tallies one: a LOADED accumulator occupies the same registers  >    as a constructed one, and endeavor 144's fit-check must see both.


---
### DEFVAR `*MMA-SCRATCH-TILE-DIMS*`

  > Endeavor 145 P3a: alist (SYM ROWS COLS) of the SLM scratch tiles bound by the LET currently  >    being exploded.  %emit-per-frag-accumulate reads it to learn a staged operand's K extent so it  >    can walk K WITHIN the tile.  Bound by %explode-register-tiles; NIL elsewhere, in which case a  >    staged operand is assumed to span exactly one native K-step (the pre-145 behaviour).  >   >    A special variable rather than a threaded parameter so %explode-rewrite-body-form — which  >    carries the endeavor-142 register block-load branches — does not have to change.


---
### DEFUN `%MMA-SCRATCH-TILE-DIMS-FROM-BINDINGS`
- **Args**: `(BINDINGS)`

  > Endeavor 145 P3a: the (SYM ROWS COLS) dims of every compile-time-shaped  >    (V (make-scratch-matrix <elem> (ROWS COLS))) binding in BINDINGS.  >   >    BUG 040: also records (V (make-scratch-matrix-ring <elem> (ROWS COLS) :ring-count N)),  >    whose PER-SLOT shape sits at the same argument position.  Without it an MMA reading from  >    a ring slot could not learn its operand's K extent and silently contracted over one  >    native K-step.  Only the MATRIX ring is recognised -- vector and tensor rings are not  >    valid 2-D MMA operands -- and the 2-integer-list guard filters anything else.  >   >    Only literal integer 2-lists are recorded; a scratch tile whose shape is derived from another  >    tensor contributes nothing and falls back to the one-K-step assumption.


---
### DEFUN `%MMA-OPERAND-EXTENT`
- **Args**: `(REF TILES WHICH)`

  > Endeavor 145 P3a: the compile-time extent (WHICH = :rows | :cols) of an  >    mma-accumulate-via-tile operand REF, or NIL if not compile-time known.  >   >    Handles both operand flavours: a register tile / ring slot (normalized to  >    (V m n syms ...) by %resolve-tile-ref) and an SLM scratch tile (via  >    *mma-scratch-tile-dims*).  >   >    BUG 040: an SLM ring slot arrives as the FORM (ring-get RING SLOT) rather than a bare  >    symbol, so it is unwrapped to RING before the *mma-scratch-tile-dims* lookup.  SLOT is  >    intentionally not inspected: every slot has the same shape, so the extent does not depend  >    on it, and demanding a compile-time slot would reject runtime-indexed SLM pipelines.


---
### DEFUN `%MMA-K-STEPS`
- **Args**: `(A B TILES SK LOCATION)`

  > Endeavor 145 P3a: how many native K-steps the staged operands span — A's COLUMN extent (Kt)  >    divided by the instruction's K.  Defaults to 1 when the shape is not compile-time known,  >    reproducing the pre-145 behaviour exactly.  >   >    Also cross-checks the operands: A is Mt x Kt and B is Kt x Nt, so A's column extent must equal  >    B's row extent.  Such a mismatch used to be silently truncated to one K-step; it is a hard error  >    now, since it can only mean the staged tiles disagree about the contraction length.


---
### DEFUN `%EMIT-PER-FRAG-ACC-LOAD`
- **Args**: `(SRC TILE-ID ENTRY)`

  > Endeavor 145 P3b: per-fragment expansion of  >    (%load-register-tile-acc TILE SRC (TY TX)) — the exact mirror of %emit-per-frag-store,  >    reading each accumulator fragment back out of SRC with P2's load-fragment-acc instead of  >    writing it.  This is where the fragment element->lane MAPPING finally becomes  >    load-bearing: the seeded gradient is non-zero, so a wrong mapping changes the answer  >    (unlike the zero-seed of P2's own spec).


---
### DEFUN `%ELEM-INTEGER-P`
- **Args**: `(ELEM)`

  > T for an element type whose primitive is an integer the MMA hardware takes.


---
### DEFUN `%ELEM-SIGNED-P`
- **Args**: `(ELEM)`

  > T for an element type whose primitive is a signed integer.


---
### DEFUN `%CANONICAL-ELEM`
- **Args**: `(ELEM)`

  > ELEM with a type accessor such as (accum q-a) resolved to the type it names.


---
### DEFUN `%ELEM-PRIM-NAME`
- **Args**: `(ELEM)`

  > The name of ELEM's underlying primitive, as a string, for a Crisp element type that may be derived  >    or an (accum T) form.  Compared by NAME because CHAR and friends are shadowed differently across  >    the packages.


---
### DEFUN `%INT-OPERAND-P`
- **Args**: `(ELEM)`

  > T for an element type an integer MMA can take as an A or B operand: 8-bit.


---
### DEFUN `%CHECK-MMA-ELEMENT-FAMILY`
- **Args**: `(A B C LOCATION)`

  > Refuses an MMA whose operands and accumulator do not belong together, where the failure used to  >    surface as `Expected FLOAT but inferred INT` or as a llvm-spirv exit code.  No hardware mixes the  >    two families, and no emulation is offered.


---
### DEFUN `%ELEM-COOP-TYPE`
- **Args**: `(ELEM)`

  > The SPIR-V cooperative-matrix component type for a Crisp element type.  >   >    Returns the Crisp type symbol to embed in a `(coop-matrix <T> rows cols use)` semantic type.  >    Anything unrecognised falls back to FLOAT — the pre-155 behaviour — so an element type this  >    function has not been taught about degrades to what the compiler did before rather than  >    erroring in a code path that has nothing to do with the user's mistake.  Shape/type agreement  >    is validated separately (see the typed :mma-shapes work); this is a lowering detail.


---
### DEFUN `%ELEM-BYTES`
- **Args**: `(ELEM)`

  > Bytes per element for a Crisp element type, for the Intel GRF register model.  >   >    This is the number that used to be a hardcoded 4 in %spv-kernel-register-demand.  It is only  >    correct to consult it now that the element type actually reaches codegen -- before endeavour  >    155 every fragment was float32 regardless of what the source asked for, so 4 was the truth  >    about the emitted code even when it was a lie about the source.


---
### DEFUN `%COOP-ELEM-OF`
- **Args**: `(TENSOR-NODE)`

  > The coop-matrix COMPONENT TYPE for an operand, derived from its tensor type's element type  >    (NOT hardcoded).  Mirrors %coop-layout-of, which derives the MemoryLayout the same way and  >    for the same reason: at a load site the operand is usually a kernel parameter carrying a  >    MANGLED type symbol, which only %TS-CANONICALIZE-TENSOR-TYPE can expand.  >    Endeavour 155.  load-fragment-a / -b previously built `(coop-matrix float ...)` outright, so  >    a bf16 operand was loaded as float32 -- the emitted SPIR-V for the bf16 benchmark kernel  >    contained exactly one float type (32-bit) and no 16-bit type at all.  >    Unresolvable types keep FLOAT, the historical behaviour.  ACCUMULATORS ARE DELIBERATELY NOT  >    ROUTED THROUGH HERE: XMX/DPAS and the NVIDIA tensor cores take bf16 operands and accumulate in  >    fp32, so an f32 accumulator paired with bf16 operands is correct, not an oversight.  >   >    Endeavour 207: an INTEGER element is returned as its primitive base (q-a -> CHAR), the same  >    answer %elem-coop-type gives a register tile of that element.  A derived name here made a q-a  >    operand load disagree with the q-a register tile it was loaded into.  Floats are unchanged.


---
### DEFUN `%SPV-FLOAT-IDS`
- **Args**: `(TXT WIDTH)`

  > Result-ids of every `TypeFloat <id> <width>` in a disassembled SPIR-V module, as strings.


---
### DEFUN `%SPV-TOKENS`
- **Args**: `(S)`

  > Whitespace-split S into a list of strings.


---
### DEFUN `%SPV-COOP-USES-P`
- **Args**: `(TXT TYPE-ID)`

  > T if any TypeCooperativeMatrixKHR in TXT names TYPE-ID as its COMPONENT TYPE (the token  >    immediately after the matrix's own result id).


---
### DEFUN `%SPV-LINES`
- **Args**: `(TXT)`

  > TXT split into lines, each tokenised.  The disassembled SPIR-V text form is one instruction per  >    line, `<word-count> <Opcode> <operands...>`, so token 1 is the opcode and token 2 is normally  >    the result id.  Parsing by line rather than by substring search matters: a bare (search  >    "Constant " ...) also matches SpecConstant, ConstantComposite and ConstantNull.


---
### DEFUN `%SPV-INT-CONSTANTS`
- **Args**: `(TXT)`

  > Alist of (result-id-string . integer-value) for every scalar OpConstant in TXT.  >   >    Needed because a cooperative matrix's Use operand is not a literal — it is an ID pointing at a  >    constant, so `use 130` means nothing until 130 is resolved to 0 / 1 / 2.


---
### DEFUN `%SPV-FLOAT-WIDTHS`
- **Args**: `(TXT)`

  > Alist of (type-id-string . width) for every OpTypeFloat in TXT.


---
### DEFUN `%SPV-USE-NAME`
- **Args**: `(USE)`

  > Human name for a cooperative-matrix Use operand value.


---
### DEFUN `VALIDATE-SPV-FP16-COOP`
- **Args**: `(SPV-PATH)`

  > Endeavour 155 — assert an fp16 (`half`) register tile reached the hardware AS fp16, on EVERY  >    operand, with an fp32 accumulator.  >   >    WHY fp16 CARRIES THE 16-BIT COVERAGE AND bf16 CANNOT.  bf16 cannot be loaded on the BMG driver  >    at all (see validate-spv-bf16-coop), so a bf16 rung can never be taken to metal here.  fp16  >    goes through the IDENTICAL typed path — same register tiles, same (8 16 16) shape, same DPAS  >    rate — and DOES load and run.  So fp16 is what makes 16-bit MMA testable end to end on Intel,  >    and bf16 rungs stay compile-and-inspect until the driver catches up.  >   >    No extension is required: fp16 is core SPIR-V.


---
### DEFUN `%MMA-ELEM-BITS`
- **Args**: `(ELEM)`

  > Bit width of a Crisp MMA element type, or NIL if unknown.


---
### DEFUN `%MMA-SHAPE-ENTRY-DIMS`
- **Args**: `(ENTRY)`

  > The (M N K) triple of an :mma-shapes ENTRY, whether it is an untyped 3-list (8 16 8) or a  >    TYPED 4-list (half 8 16 16).


---
### DEFUN `%MMA-SHAPE-ENTRY-TYPE`
- **Args**: `(ENTRY)`

  > The declared element type of a TYPED :mma-shapes entry, or NIL for an untyped 3-list.


---
### DEFUN `%MMA-SHAPE-FOR-ELEM`
- **Args**: `(SHAPES ELEM)`

  > The (M N K) entry of SHAPES appropriate to element type ELEM, or NIL if none is.  >   >    A TYPED entry wins outright when its declared type matches.  Otherwise the width rule applies:  >    K x element-bits is a constant fragment footprint, so the right entry is the one whose K equals  >    that constant divided by the element width.  The constant is read off the profile's own float  >    entry rather than hardcoded, so a part with a different footprint still resolves correctly.


---
### DEFUN `%REGISTER-TILE-ELEMS-FROM-BINDINGS`
- **Args**: `(BINDINGS)`

  > Alist (SYM . ELEM) for every register-tile or register-tile-ring binding in BINDINGS.  >    Both constructors put the element type in the same position: (make-register-tile* ELEM (M N) ...).  >   >    Endeavour 207: ELEM may be a type ACCESSOR such as (accum q-a).  It is recorded resolved  >    (%canonical-elem -> Q-A-ACCUM); before, anything but a symbol was dropped, and the tile then read  >    back as FLOAT.


---
### DEFUN `%REGISTER-TILE-ELEM-OF`
- **Args**: `(NAME)`

  > The element type recorded for register tile NAME, or FLOAT when unknown (pre-155 behaviour).


---
### DEFUN `%WARP-GRID-DIMS`
- **Args**: `(N-WARPS M-FRAGS N-FRAGS)`

  > Endeavour 155: factor N-WARPS into a (GM . GN) 2-D warp grid over an M-FRAGS x N-FRAGS fragment  >    grid, or NIL when no factorisation divides both axes evenly (caller then walks linearly).  >   >    Prefers the SQUAREST per-warp block, minimising |m-frags/GM - n-frags/GN|.  That is what  >    maximises operand sharing: a warp holding an mp x np block needs mp A-fragments and np  >    B-fragments, and for a fixed mp*np the SUM mp+np is smallest when they are equal.  A row strip  >    (GM=1) is the degenerate worst case -- np = n-frags, so every warp needs the whole of B.


---
### DEFUN `%WARP-GRID-FROM-BINDINGS`
- **Args**: `(BINDINGS CONTEXT LOCATION)`

  > Scan a LET's BINDINGS for the accumulator register-tile that carries :warps and return the  >    (GM . GN) warp grid implied by its fragment grid and participating-warp count, else NIL.  >   >    Only the ACCUMULATOR defines the grid: it is the tile whose fragments are partitioned one-per-  >    warp, and the operands merely follow that partition.


---
### DEFUN `%OPERAND-WARP-DIVISOR`
- **Args**: `(OPERAND)`

  > How many DISTINCT slices an operand tile has under the current *WARP-GRID*: GM for :a (warps in  >    a grid row share A rows), GN for :b (warps in a column share B columns), 1 otherwise.


---
### DEFUN `%WARP-SLICE-EXTENT`
- **Args**: `(ENTRY OPERAND)`

  > For a warp-sliced operand ENTRY, how many fragments along its SLICED axis one warp holds --  >    mp for :a (rows), np for :b (columns) -- or NIL when the tile is not sliced.  >   >    ENTRY is (NAME M N SYMS N-TRUE FIRST-TRUE OPERAND); sliced means a warp grid is in scope and  >    this tile's N-TRUE exceeds 1, i.e. it carried its own :warps mask.


---
### DEFUN `%SPV-I64-TYPE-IDS`
- **Args**: `(TXT)`

  > Result-ids of every 64-bit OpTypeInt in TXT.


---
### DEFUN `VALIDATE-SPV-TILE-ADDRESS-ARITH`
- **Args**: `(SPV-PATH)`

  > Endeavour 155 rung 04 — assert tile address arithmetic does not scale PER FRAGMENT.  >   >    Counts 64-bit OpIMul against OpCooperativeMatrixLoadKHR.  Address computation is per-TILE work  >    and fragment loads are per-FRAGMENT work, so more 64-bit multiplies than loads means the  >    arithmetic is being redone for every fragment -- which on Xe is an EMULATED multiply  >    (mul/mach/macl, no native 64-bit multiply) and measured ~98% of the emitted instruction stream.  >   >    A ratio rather than a threshold, deliberately: absolute instruction counts move with tile shape  >    and compiler version, but 'address math must not be per-fragment' is the actual property.  >   >    DEGRADES TO PASS when llvm-spirv is unavailable, matching the other .spv validators.


---
### DEFUN `%SPV-DISASM`
- **Args**: `(SPV-PATH)`

  > Disassembled SPIR-V text for SPV-PATH, or NIL when llvm-spirv is unavailable.  >   >    Degrades to NIL rather than erroring, matching %validate-coop-operand-elem: a CUDA-only box has  >    no bundled bin/llvm-spirv, and a missing tool should not read as a failing kernel.


---
### DEFUN `VALIDATE-SPV-SPLIT-BARRIER`
- **Args**: `(SPV-PATH)`

  > Endeavour 157 rung 01 — assert BOTH halves of the split barrier reached SPIR-V.  >   >    Checks three things, because two of them can be right while the third is wrong:  >      * ControlBarrierArriveINTEL is present   -- the announcement half  >      * ControlBarrierWaitINTEL is present     -- the blocking half  >      * Capability SplitBarrierINTEL declared  -- the driver is actually asked for the feature  >   >    A module missing the capability may still load on a permissive driver and fail on a strict one,  >    which is the kind of difference that shows up as someone else's bug report.


---
### DEFUN `VALIDATE-SPV-FUSED-BARRIER-UNCHANGED`
- **Args**: `(SPV-PATH)`

  > Endeavour 157 rung 02 — assert the FUSED (sync-workgroup) is untouched.  >   >    A regression guard.  Teaching a builtin that has always taken zero arguments to accept one is  >    exactly the change that quietly alters the zero-argument path, and every kernel Crisp has ever  >    shipped uses that path.  So: a plain ControlBarrier must be present, and NEITHER split op may  >    appear -- a fused barrier that silently became a split pair would deadlock differently, not  >    compute differently.


---
### DEFUN `%SPV-SCALAR-LOAD-COUNT`
- **Args**: `(SPV-PATH WIDTH)`

  > Endeavour 180.  The number of OpLoad instructions in SPV-PATH whose result is the WIDTH-bit  >    float type (32 or 64), read from `llvm-spirv --to-text`; NIL when llvm-spirv is unavailable.  >    Counts only inside functions NOT named *_grad, so a --differentiate module (forward + gradient  >    kernel) counts the forward kernel alone.  In the specs' streaming kernels (B[i] = 2*A[i]) every  >    such load is a load of A: the loads per trip of the unrolled loop plus its remainder loop's one.


---
### DEFUN `%SPV-CACHE-CONTROL-CENSUS`
- **Args**: `(SPV-PATH)`

  > Endeavour 192.  Read SPV-PATH (llvm-spirv --to-text) and return, as a plist:  >      :load-deco  hash id -> list of (level control) from `Decorate ID CacheControlLoadINTEL L C`  >      :store-deco hash id -> list of (level control) from `Decorate ID CacheControlStoreINTEL L C`  >      :load-ptrs  pointer ids of every OpLoad   (`N Load TYPE RESULT PTR ...`)  >      :store-ptrs pointer ids of every OpStore  (`N Store PTR VALUE ...`)  >    or NIL when llvm-spirv is unavailable.


---
### DEFUN `%SPV-CACHE-FAIL`
- **Args**: `(FMT &REST ARGS)`

  > Endeavour 192.  Print a FAIL line (the SPIR-V validators report on stdout, like 180's) and return NIL.


---
### DEFUN `%SPV-DECO-IS`
- **Args**: `(DECO LEVEL CONTROL)`

  > Endeavour 192.  T when the decoration list DECO contains (LEVEL CONTROL).


---
### DEFUN `VALIDATE-SPV-CACHE-STREAMING-LOADS`
- **Args**: `(SPV-PATH)`

  > Endeavour 192 / spec 11: A is :streaming, B is not.  Some load goes through a CacheControlLoadINTEL  >    pointer; every such pointer is L1 Streaming + L3 Streaming (0 2 / 1 2); no pointer is  >    store-decorated.


---
### DEFUN `VALIDATE-SPV-CACHE-STREAMING-STORES`
- **Args**: `(SPV-PATH)`

  > Endeavour 192 / spec 12: C is :streaming.  Some store goes through a CacheControlStoreINTEL pointer;  >    every such pointer is L1 Streaming + L3 Streaming (0 3 / 1 3); no pointer is load-decorated.


---
### DEFUN `VALIDATE-SPV-CACHE-COOP-STREAMING`
- **Args**: `(SPV-PATH)`

  > Endeavour 192 / spec 16: an Intel XMX matmul whose A, B, C are :streaming.  Some id carries  >    CacheControlLoadINTEL L1+L3 Streaming (0 2 / 1 2) and some id CacheControlStoreINTEL L1+L3  >    Streaming (0 3 / 1 3); no decoration names any other control.


---
### DEFUN `%VALIDATE-SPV-STREAM-LOADS`
- **Args**: `(SPV-PATH WIDTH LO HI WHAT)`

  > Endeavour 180.  T when SPV-PATH has between LO and HI (inclusive; HI NIL = no limit) WIDTH-bit  >    float loads; prints WHAT on failure.  Skips (T) when llvm-spirv is unavailable.


---
### DEFUN `VALIDATE-SPV-STREAM-UNROLLED-X4`
- **Args**: `(SPV-PATH)`

  > Endeavour 180: the float stream loop is unrolled x4 -- at least 4 float loads (body), at most 5  >    (plus the remainder loop's one).


---
### DEFUN `VALIDATE-SPV-STREAM-UNROLLED-X8`
- **Args**: `(SPV-PATH)`

  > Endeavour 180: the float stream loop is unrolled x8 -- 8 or 9 float loads.


---
### DEFUN `VALIDATE-SPV-STREAM-DOUBLE-UNROLLED-X2`
- **Args**: `(SPV-PATH)`

  > Endeavour 180: the double stream loop is unrolled x2 (16 bytes in flight) -- 2 or 3 double loads,  >    never the 4+ a fixed x4 would give.


---
### DEFUN `VALIDATE-SPV-STREAM-NOT-UNROLLED`
- **Args**: `(SPV-PATH)`

  > Endeavour 180: (unroll nil) -- exactly one float load, the loop as it was.


---
### DEFUN `VALIDATE-PTX-HAS-NOUNROLL-PRAGMA`
- **Args**: `(FILE PTX-TEXT)`

  > Endeavour 180: {llvm.loop.unroll.disable} reached the PTX as .pragma "nounroll", so ptxas  >    leaves the loop alone too.


---
### DEFUN `%PTX-MINNCTAPERSM`
- **Args**: `(PTX-TEXT)`

  > Endeavour 182.  The integer of the first .minnctapersm directive in PTX-TEXT, or NIL.


---
### DEFUN `%VALIDATE-PTX-MINNCTAPERSM`
- **Args**: `(PTX-TEXT EXPECTED)`

---
### DEFUN `VALIDATE-PTX-MINNCTAPERSM-4`
- **Args**: `(FILE PTX-TEXT)`

  > Endeavour 182: the entry carries launch bounds with .minnctapersm 4 (and a .maxntid).


---
### DEFUN `VALIDATE-PTX-MINNCTAPERSM-2`
- **Args**: `(FILE PTX-TEXT)`

  > Endeavour 182: the entry carries launch bounds with .minnctapersm 2 (and a .maxntid).


---
### DEFUN `VALIDATE-PTX-NO-MINNCTAPERSM`
- **Args**: `(FILE PTX-TEXT)`

  > Endeavour 182: the entry carries NO launch bounds -- ptxas keeps its default register budget.


---
### DEFUN `%SPV-PREFETCH-SHAPES`
- **Args**: `(TXT)`

  > List of (BLOCK-WIDTH . BLOCK-HEIGHT) for every Subgroup2DBlockPrefetchINTEL in TXT, with the  >    constant IDs resolved to integers.  Operand order is  >      ElementSize BlockWidth BlockHeight BlockCount SrcBase MemWidth MemHeight MemPitch Coord  >    and %spv-lines keeps the leading word-count token, so BlockWidth is the FOURTH token and  >    BlockHeight the FIFTH.  >   >    Resolution goes through the EXISTING %spv-int-constants (src/mma.lisp), which returns an ALIST.  >    An earlier version of this file defined its own hash-table-returning %spv-int-constants and  >    silently clobbered that one, breaking validate-spv-bf16-coop / -fp16-coop with "hash-table is  >    not of type LIST".  Check for an existing definition before adding a helper to this overlay.


---
### DEFUN `%VALIDATE-PREFETCH-SHAPE-LIST`
- **Args**: `(SHAPES EXPECTED-COUNT WHERE)`

  > Shared body for both 158 validators: SHAPES must have EXPECTED-COUNT entries and every one must  >    be the 32x16 hardware block.  WHERE names the rung for the failure message.


---
### DEFUN `VALIDATE-SPV-PREFETCH-PARTITIONED`
- **Args**: `(SPV-PATH)`

  > Endeavour 158 rung 01 — :warp-partitioned actually distributed the footprint.  >   >    The kernel prefetches a 128x256 footprint, which is 4x16 = 64 blocks of 32x16, over 16 warps.  >    That is 4 ROUNDS, so exactly FOUR prefetch instructions must be emitted, each of the hardware  >    shape.  Partitioned: 4 static instructions x 16 warps = 64 issues, covering 64 blocks once  >    each.  Unpartitioned, the same coverage needs 64 static forms that EVERY warp runs = 1024  >    issues.  That 16x is what made round-2 arm B read 2.6x slower, and no correctness check can  >    see it.


---
### DEFUN `VALIDATE-SPV-PREFETCH-UNPARTITIONED`
- **Args**: `(SPV-PATH)`

  > Endeavour 158 rung 02 — prefetch-tile WITHOUT :warp-partitioned is untouched.  >   >    A regression guard, not a feature test.  Adding a keyword to a form that has never had one is  >    exactly the change that quietly alters the path without it, and every prefetch kernel Crisp has  >    shipped (benchmarks/matmul/_kdepth/pf*.crisp, sec4_fused_relu) takes that path.  A 32x16 :size  >    must still emit exactly ONE prefetch of that shape, issued by every subgroup.


---
### DEFVAR `*TCGEN05-ACC-DIMS*`

  > Endeavour 208.  tcgen05 accumulator record type -> (M N ELEM).


---
### DEFVAR `*TCGEN05-COLUMNS*`

  > Endeavour 208.  (KERNEL . LOCATION) of a make-tcgen05-accumulator let binding -> its first  >    tensor-memory column.  Keyed by SITE, so re-analysing the same binding reuses its columns and two  >    bindings that happen to share a name do not.


---
### DEFVAR `*TCGEN05-SYNC-SITES*`

  > Endeavour 208.  (KERNEL . LOCATION) of a synchronous tcgen05 accumulate -> its mbarrier index.


---
### DEFVAR `*TCGEN05-KERNELS*`

  > Endeavour 208.  KERNEL (upper-case string) -> plist (:columns C :sync-sites S): the tensor-memory  >    columns its accumulators occupy and how many synchronous accumulate sites it has.  The kernel  >    prologue and epilogue (generate-function-body) read it to allocate, initialise and free.


---
### DEFVAR `*TCGEN05-ROLE-WARPS*`

  > Endeavour 208.  (FIRST-WARP . COUNT) of the with-warp-specialization role being analysed, NIL  >    outside any role.  The issuing thread of an MMA is lane 0 of FIRST-WARP (warp 0 outside a role),  >    and the epilogue rule reads COUNT.


---
### DEFUN `%208-KERNEL-KEY`
- **Args**: `(CONTEXT)`

  > Endeavour 208.  The function being compiled, as an upper-case string, or NIL.


---
### DEFUN `%208-KERNEL-INFO`
- **Args**: `(KEY)`

  > Endeavour 208.  KEY's entry in *tcgen05-kernels*, created empty on first use.


---
### DEFUN `%TCGEN05-ARCH-OK-P`

  > Endeavour 208.  T when the target is PTX for an architecture with tcgen05: the sm_100a family.  >    Plain sm_100 is NOT enough -- the tcgen05 instructions are architecture-specific, and PTX built  >    for .target sm_100 refuses them.


---
### DEFUN `%TCGEN05-REQUIRE-ARCH`
- **Args**: `(FORM-NAME LOCATION)`

  > Endeavour 208.  Refuse FORM-NAME unless the target has tcgen05 (D-208-1).


---
### DEFUN `%TCGEN05-ACC-TYPE-NAME`
- **Args**: `(M N ELEM)`

  > Endeavour 208.  The minted tcgen05 accumulator record name.


---
### DEFUN `%TCGEN05-ACC-TYPE-P`
- **Args**: `(TYPE-NAME)`

  > Endeavour 208.  T if TYPE-NAME is a minted tcgen05 accumulator record type.


---
### DEFUN `%ENSURE-TCGEN05-ACC-TYPE`
- **Args**: `(M N ELEM)`

  > Endeavour 208.  Mint (once) the record naming a tensor-memory accumulator.  It holds none of the  >    M x N values -- those live in tensor memory -- only two uint fields:  >      COLUMN  the accumulator's first column, relative to the kernel's tensor-memory allocation;  >      FRESH   1 until the first MMA after (re)initialisation.  That MMA OVERWRITES D (the ISA's  >              enable-input-d predicate is false), so tensor memory never needs zeroing (D-208-5).


---
### DEFUN `%ENSURE-TCGEN05-ROW-TYPE`

  > Endeavour 208.  Mint (once) the record one tcgen05.ld.32x32b.x32 fills: 32 float fields, the  >    32 consecutive columns of the calling thread's own tensor-memory lane (its accumulator row).


---
### DEFUN `%TCGEN05-CHECK-ACC-SHAPE`
- **Args**: `(M N LOCATION)`

  > Endeavour 208, phase 1.  M = 128 (the full 128-lane datapath, 'Layout D'); N a multiple of 16 in  >    [16, 256] -- the PTX table allows steps of 8 at M = 128 for kind::f16, but CUTLASS's tf32 atom asks  >    16, and 16 is valid under both until metal says otherwise.


---
### DEFUN `ANALYZE-%TCGEN05-RESET`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (%tcgen05-reset D) -> D with its columns kept and FRESH set: the re-initialisation  >    `(set! D (make-tcgen05-accumulator ..))` is rewritten to (set! D (%tcgen05-reset D)) by the let  >    pre-pass, because a set!'s value is analysed without knowing its target.


---
### DEFUN `ANALYZE-%IN-WARP-ROLE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (%in-warp-role FIRST COUNT BODY..) -- with-warp-specialization's role body,  >    analysed as (progn BODY..) with *tcgen05-role-warps* bound to (FIRST . COUNT).  The node is the  >    progn's, so the IR is unchanged; only the tcgen05 forms read the binding.


---
### DEFUN `%TCGEN05-16BIT-ELEM-P`
- **Args**: `(ELEM)`

  > Endeavour 208.  T for half / bfloat16.


---
### DEFUN `%208-ISSUE-WARP`

  > Endeavour 208.  The warp whose lane 0 issues tcgen05.mma / tcgen05.commit: the first warp of the  >    enclosing with-warp-specialization role, else warp 0 (D-208-7).  MMA and commit must come from  >    the SAME thread -- a commit tracks only the MMAs its own thread issued -- and this rule gives both  >    the same one.


---
### DEFUN `ANALYZE-%TCGEN05-MMA`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (%tcgen05-mma D A B K [BAR]) -> the semantic-tcgen05-op :mma node, typed as D.  >    A / B become (~ tile 0 0) so codegen's third value is the shared-memory base (as for wgmma).  A  >    site without BAR is synchronous and gets its own mbarrier index in this kernel.  >    Endeavour 213: :b-mn T in the plist when the enclosing accumulate said :b-major :mn.


---
### DEFUN `ANALYZE-TCGEN05-COMMIT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (tcgen05-commit BAR): BAR arrives once every tcgen05 MMA the issuing thread has  >    issued so far has finished (D-208-3).  Issued by the same thread as the MMAs (%208-issue-warp).


---
### DEFUN `ANALYZE-%TCGEN05-FENCE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (%tcgen05-fence-after) / (%tcgen05-fence-before): tcgen05.fence::after_thread_sync  >    / ::before_thread_sync, ordering tensor-memory access against the thread synchronisation around it.


---
### DEFUN `%208-DECLARED-LOCAL-SIZE`
- **Args**: `(CONTEXT)`

  > Endeavour 208.  The kernel's (local-size :set-to ..) thread count, or NIL when not a compile-time  >    constant.


---
### DEFUN `%TCGEN05-CHECK-EPILOGUE-THREADS`
- **Args**: `(CONTEXT LOCATION)`

  > Endeavour 208 (D-208-6).  Reading a tcgen05 accumulator back is a warpgroup's job: warp w of a  >    warpgroup may read only tensor-memory lanes 32(w mod 4) .. +31, so it takes four consecutive warps  >    to cover 128 rows.  Inside a role the role must be 4 warps; outside one the kernel must be 128  >    threads.


---
### DEFUN `%208-REWRITE-ACC-REINIT`
- **Args**: `(FORM)`

  > Endeavour 208.  FORM with every (set! X (make-tcgen05-accumulator ...)) rewritten to  >    (set! X (%tcgen05-reset X)).  STRUCTURE-PRESERVING: a subtree containing no such pattern is returned  >    as the SAME conses (EQ), because source positions are looked up by cons identity -- copying every let  >    body lost the file:line of every die / log site (193-logging-output printed `DIE ?:0`).


---
### DEFUN `%208-ANALYZE-LET`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  LET: the accumulator re-initialisation rewrite, then the existing let analyzer.  >    EXPR itself is passed through untouched (EQ) when nothing is rewritten.  >    Possible cleanup: a first line in analyze-let-with-tile-explosion.


---
### DEFVAR `*TCGEN05-RING-DIMS*`

  > Endeavour 208.  tcgen05 accumulator RING record type -> (M N ELEM RING-COUNT).


---
### DEFUN `%ENSURE-TCGEN05-RING-TYPE`
- **Args**: `(M N ELEM COUNT)`

  > Endeavour 208.  Mint (once) the record naming a RING of COUNT tensor-memory accumulators: one uint  >    field, COLUMN, the first column of slot 0.  Slot i starts at COLUMN + i*N.


---
### DEFUN `%TCGEN05-RING-TYPE-P`
- **Args**: `(TYPE-NAME)`

  > Endeavour 208.  T if TYPE-NAME is a minted tcgen05 accumulator ring type.


---
### DEFUN `%208-ASSIGN-COLUMNS`
- **Args**: `(CONTEXT LOCATION NCOLS FORM-NAME)`

  > Endeavour 208.  The first tensor-memory column of the binding at LOCATION, assigned on first sight  >    (NCOLS columns); refused when the kernel's total passes 512 (D-208-4).


---
### DEFUN `%208-ANALYZE-RING-GET`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (ring-get RING i) on a tcgen05 accumulator ring -> accumulator i, FRESH, at column  >    COLUMN + i*N.  Every other ring goes to analyze-ring-get-expression unchanged.  >    Possible cleanup: a first clause in analyze-ring-get-expression.


---
### DEFUN `%208-SOURCE-TYPE`
- **Args**: `(SRC ENV CONTEXT LOCATION)`

  > Endeavour 208.  The type of a store source SRC when it is a symbol or a (ring-get ..) form, else  >    NIL.  Only used to spot a tcgen05 accumulator; anything that fails to analyse here is left to the  >    original analyzer.


---
### DEFUN `%208-ANALYZE-TMA-STORE`
- **Args**: `(EXPR SRC CONVERT ENV CONTEXT LOCATION)`

  > Endeavour 208.  (store-tile-at (to-bfloat16 D) C (ROW COL) :via :tma) for a tcgen05 accumulator D:  >    the semantic-tcgen05-op :tma-store node.  Pass 1 (%199-scan-register-tma-store) already registered  >    C's store descriptor (16 x 64 boxes, SWIZZLE_128B) and the function's staging buffer; the rules are  >    199's -- a 16-bit conversion, N a multiple of 64, C a kernel tensor of that element, a compile-time  >    local size -- plus the warpgroup rule (D-208-6).


---
### DEFUN `%208-ACC-ELEM`
- **Args**: `(ELEM FORM-NAME LOCATION)`

  > Endeavour 208 phase 3.  The canonical element type of a tcgen05 accumulator.  Accepted: float (an  >    f32 accumulator, for 16-bit and tf32 operands), or a 32-bit integer -- int, uint, a type derived  >    from one, or (accum Q) -- for kind::i8's s32 accumulator.  Anything else is refused, naming  >    FORM-NAME.


---
### DEFUN `%ENSURE-TCGEN05-ROW-TYPE-S32`

  > Endeavour 208 phase 3.  The s32 twin of TCGEN05-ROW32-F32: 32 int fields, the 32 consecutive  >    columns of the calling thread's own tensor-memory lane, for an integer accumulator.


---
### DEFUN `%208-ACC-INT-P`
- **Args**: `(ACC-TYPE)`

  > Endeavour 208 phase 3.  T when ACC-TYPE (a minted tcgen05 accumulator record) holds s32.


---
### DEFUN `ANALYZE-%TCGEN05-LD`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (%tcgen05-ld D CHUNK) -> the 32 columns [32*CHUNK, 32*CHUNK+32) of the calling  >    thread's accumulator row, as a TCGEN05-ROW32-F32 record (tcgen05.ld.32x32b.x32 + wait::ld).  >    Phase 3: an s32 accumulator reads into TCGEN05-ROW32-S32 instead -- the same instruction, the  >    32-bit cells taken as int.


---
### DEFUN `ANALYZE-MAKE-TCGEN05-ACCUMULATOR`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (make-tcgen05-accumulator float (M N) 0.0) -> a tensor-memory accumulator.  >    Phase 3: (make-tcgen05-accumulator int (M N) 0), or (accum Q) for a def-qint Q, is an s32  >    accumulator for kind::i8; it also takes N columns (one 32-bit cell per element).  >    It must initialise a let binding: its columns are assigned per binding SITE, N columns for a float  >    accumulator, and the kernel's total may not exceed the 512 a CTA has (D-208-4).  The init must  >    be zero (D-208-5).  `(set! D (make-tcgen05-accumulator ..))` re-initialises D in place: the let  >    pre-pass rewrites it to (%tcgen05-reset D), which keeps D's columns and marks it FRESH.


---
### DEFUN `ANALYZE-MAKE-TCGEN05-ACCUMULATOR-RING`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (make-tcgen05-accumulator-ring float (M N) :ring-count R) -> R accumulators in  >    R*N consecutive tensor-memory columns.  (ring-get RING i) is accumulator i, FRESH: the first MMA  >    into it overwrites.  Two slots let the epilogue drain tile t while the MMAs of tile t+1 run.  >    Phase 3: an integer element (int, (accum Q)) makes s32 slots, as for make-tcgen05-accumulator.


---
### DEFUN `%208-MMA-KIND`
- **Args**: `(ELEM)`

  > Endeavour 208.  For an operand element ELEM: (values KIND K-PER-INSTRUCTION FORMAT-CODE), the  >    tcgen05.mma .kind, the K one instruction covers (always 32 bytes), and the a/b_format code of the  >    instruction descriptor.  NIL for an element with no kind yet.  >   >    Phase 3: an 8-bit integer (char, uchar, or a type derived from one, e.g. a def-qint) is kind::i8,  >    K = 32, format INT8 = 1 / UINT8 = 0 (CUTLASS UMMA::S8Format).  A and B carry their own format,  >    so the four sign pairs are one instruction.


---
### DEFVAR `*210-STORE-TRANSFORM*`

  > Endeavour 210 (F-210-1).  The #'F of a tcgen05 accumulator store's :transformF while that store is  >    analyzed (bound by %210-store-front), else NIL.  %tcgen05-store-rewrite-origin applies it to each  >    element read from tensor memory, before any narrowing conversion.


---
### DEFUN `%210-SPLIT-TRANSFORMF`
- **Args**: `(KEYS)`

  > Endeavour 210.  (values FN-FORM OTHER-KEYS) for a store's keyword tail KEYS: FN-FORM is the value of  >    :transformF (NIL when absent) and OTHER-KEYS the remaining key/value pairs, in order.  A KEYS of odd  >    length is returned whole with FN-FORM NIL, for the analyzer to report.


---
### DEFUN `%210-ACCUMULATOR-KIND`
- **Args**: `(SRC ENV CONTEXT LOCATION)`

  > Endeavour 210.  What kind of MMA accumulator the (conversion-peeled) store source SRC is:  >    :tcgen05, :wgmma, :register-tile (an un-exploded tile), :fragment (a PTX fragment record or a SPIR-V  >    cooperative matrix), or NIL for anything else (a scratch tile, a global tensor ...).


---
### DEFUN `%210-REPLACE-STORE-SOURCE`
- **Args**: `(SRC-FORM NEW)`

  > Endeavour 210.  SRC-FORM (a store's source: X, or a peelable conversion (to-half X) / (to-q8 X M))  >    with its accumulator X replaced by NEW, so the rewritten store peels exactly as the original.


---
### DEFUN `%210-STORE-FRONT`
- **Args**: `(EXPR ENV CONTEXT LOCATION BASE AT-P)`

  > Endeavour 210 (F-210-1).  Front end of the store-tile (AT-P NIL) / store-tile-at (AT-P T) analyzers  >    for an MMA ACCUMULATOR source; BASE is the analyzer it fronts (208's).  Non-accumulator sources go  >    to BASE untouched -- the generic tile store implements its own options, :transformF included.  >    For an accumulator:  >      * an option it does not support is refused (it used to be ignored): store-tile takes only  >        :transformF, store-tile-at also :via;  >      * :transformF #'F on tcgen05 binds *210-store-transform* around BASE (refused with :via :tma);  >      * :transformF #'F on wgmma / a fragment / an un-exploded register tile becomes  >          (let ((tmp SRC)) (map-elements! tmp #'F) (store.. CONV(tmp) DEST COORDS OTHER-KEYS..))  >        -- map-elements!'s own lowering, on a copy, so the accumulator itself is not changed.


---
### DEFUN `%TCGEN05-STORE-REWRITE-ORIGIN`
- **Args**: `(TILE DEST ROW-ORIGIN COL-ORIGIN N &OPTIONAL CONVERT ELEM)`

  > Endeavour 208.  Store the 128 x N tcgen05 accumulator TILE into DEST with its top-left element at  >    (ROW-ORIGIN COL-ORIGIN).  Thread t of the warpgroup owns row 32(warp mod 4) + lane (Layout D: row  >    m is tensor-memory lane m).  Per chunk of 32 columns: one tcgen05.ld into registers, then the  >    row's 32 elements -- Endeavour 215: as 4 runs of 8 (%store-run, 16-byte vector stores) when the  >    row is contiguous and the chunk's first element 16-byte aligned (%run-ok-p); else as 16 packed  >    pairs (endeavour 197) when the first pair is adjacent and aligned; else as scalars.  A  >    fence::after_thread_sync opens the store (the accumulator was completed by another thread's MMA)  >    and a fence::before_thread_sync closes it (the next MMA into these columns must not overtake the  >    reads).  CONVERT as in %wgmma-store-rewrite-origin.  >    Phase 3: ELEM is the accumulator's element type.  With no CONVERT, an element of a DERIVED  >    integer accumulator such as (accum q-a) is raw-cast to it (207's %store-frag-elem-cast): the s32  >    row record holds plain int, and the destination element holds exactly its own type.  >    Endeavour 210 (F-210-1): when *210-store-transform* is bound (a store's :transformF), each element  >    read from tensor memory is passed through that function first.


---
### DEFUN `%208-ANALYZE-STORE-TILE-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  store-tile: a tcgen05 accumulator source is stored by %tcgen05-store-rewrite-origin  >    at the tile-grid origin (BTY*M, BTX*N); anything else goes to analyze-store-tile-mma unchanged.  >    Possible cleanup: a clause in analyze-store-tile-mma.  >    Phase 3: passes the accumulator's element, for the derived-integer cast.  >   >    Endeavour 210: %208-analyze-store-tile (below) fronts this with %210-store-front.


---
### DEFUN `%208-ANALYZE-STORE-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  store-tile: a tcgen05 accumulator source is stored by %tcgen05-store-rewrite-origin  >    at the tile-grid origin (BTY*M, BTX*N); anything else goes to analyze-store-tile-mma unchanged.  >    Endeavour 210: fronted by %210-store-front (options on an accumulator store, :transformF).


---
### DEFUN `%208-ANALYZE-STORE-TILE-AT-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  store-tile-at: a tcgen05 accumulator source is stored at the absolute (ROW COL)  >    origin, directly or with :via :tma (%208-analyze-tma-store).  Anything else goes to  >    analyze-store-tile-at-mma.  Possible cleanup: a clause in analyze-store-tile-at-mma.  >    Phase 3: passes the accumulator's element, for the derived-integer cast.  >   >    Endeavour 210: %208-analyze-store-tile-at (below) fronts this with %210-store-front.


---
### DEFUN `%208-ANALYZE-STORE-TILE-AT`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  store-tile-at: a tcgen05 accumulator source is stored at the absolute (ROW COL)  >    origin, directly or with :via :tma; anything else goes to analyze-store-tile-at-mma.  >    Endeavour 210: fronted by %210-store-front (options on an accumulator store, :transformF).


---
### DEFUN `%208-BLOCK-INFO`
- **Args**: `(ELEM)`

  > Endeavour 208 phase 4.  When ELEM names a def-microfloat-block, its tcgen05 plist:  >      :name :base :scale :vec   the block (names as strings; :vec the block size in elements)  >      :kind        the tcgen05.mma kind, with its scale_vec, or NIL when no kind fits the block  >      :epb         codes per byte (2 for fp4, 1 for fp8)  >      :fmt :sfmt   the a/b_format and scale_format codes of the block-scaled instruction descriptor  >      :spi         scales per row one instruction consumes (4X 4, 2X 2, 1X 1)  >    NIL when ELEM is not a block.


---
### DEFUN `%208-BLOCK-STEP`
- **Args**: `(INFO)`

  > Endeavour 208 phase 4.  (values K-ELEMS SCALES-PER-ROW ATOMS-PER-STEP) of one tcgen05 call on block  >    INFO: K is one 128-byte swizzle atom of codes (256 fp4, 128 fp8); a row then has K/vec scales, which  >    is K/vec/4 512-byte scale atoms per 128 rows.


---
### DEFVAR `*208-SCALE-LAYOUTS*`

  > Endeavour 208 phase 4.  Kernel name (string) -> list of (:scales S :of A :layout L), the kernel's  >    (scale-layout S :of A L) declarations, names as downcased strings.  Set when the kernel's source is  >    visited (before pass 1).


---
### DEFUN `%208-SYM=`
- **Args**: `(X NAME)`

  > Endeavour 208.  T when X is a symbol named NAME (any package).


---
### DEFUN `%208-RW-LIST`
- **Args**: `(LIST TILES)`

  > Endeavour 208 phase 4.  %208-rw over the elements of LIST; the SAME conses back when nothing changed  >    (source positions are keyed by cons identity).


---
### DEFUN `%208-TREE-HAS-BLOCK-SCRATCH-P`
- **Args**: `(FORM)`

  > Endeavour 208 phase 4.  T when FORM contains a make-scratch-matrix(-ring) of a microfloat block.  >    The cheap test that keeps every other kernel's source untouched (EQ).


---
### DEFUN `ANALYZE-%208-LOAD-SCALES`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208 phase 4.  (%208-load-scales S SRC SF (ROW-TILE K-TILE) BAR BLOCK ROWS): copy the scale  >    atoms of SRC's tile (ROW-TILE K-TILE) from the :blocked-128x4 vector S into the scales tile SF, on  >    BAR.  Emitted by the source rewrite in front of the codes load.  The atoms of one row block for one  >    K-step are contiguous: (rb * K/(vec*4) + kt * aps) * 512, aps*512 bytes; ROWS/128 row blocks.


---
### DEFVAR `*213-TCGEN05-B-MN*`

  > Endeavour 213.  T while analyzing the %tcgen05-mma that a tcgen05-accumulate-via-tile with :b-major :mn  >    rewrote to; analyze-%tcgen05-mma copies it into the node's plist as :b-mn.


---
### DEFUN `ANALYZE-TCGEN05-ACCUMULATE-VIA-TILE-BASE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (tcgen05-accumulate-via-tile (M N K) D A B :swizzle :128b [:on-complete BAR])  >    -> (set! D (%tcgen05-mma D A B K [BAR])).  D += A.B over K, issued by one thread into tensor memory.  >   >    Without :on-complete it is SYNCHRONOUS (D-208-2): the issuing thread commits to a compiler-owned  >    mbarrier and every thread executing the form waits on it.  With :on-complete BAR it commits to BAR  >    and returns at once.  >   >    Operands: half / bfloat16 (kind::f16, K = 64) or float (kind::tf32, K = 32) -- either way one  >    128-byte swizzle atom of K, four instructions.  >    Phase 3: char / uchar (or types derived from them, e.g. def-qint) are kind::i8, K = 128, into an  >    s32 accumulator.  The signs of A and B are independent.  The element-family rule is 204's  >    (%check-mma-element-family); the qint-role rule is 207's, applied by %qint-mma-walk over the LET.  M = 128; A (M K) and B (N K) K-major in shared  >    memory as a :128b TMA load lays them down.  >   >    Endeavour 208 phase 4: analyze-tcgen05-accumulate-via-tile (below) wraps this; block  >    tiles go to the block-scaled path first.  >   >    Endeavour 213: :b-major :mn declares B as (K N) -- MN-major, the plain `a @ b` layout -- read with  >    the instruction descriptor's transpose-B bit.  16-bit elements only (as wgmma's, endeavour 198).  >    The flag reaches %tcgen05-mma's node through *213-tcgen05-b-mn*.


---
### DEFUN `ANALYZE-TCGEN05-ACCUMULATE-VIA-TILE`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208.  (tcgen05-accumulate-via-tile (M N K) D A B :swizzle :128b [:on-complete BAR]).  >    Phase 4: A and B are block tiles (the source rewrite added :%block-a / :%sf-a / :%block-b / :%sf-b)  >    -> (set! D (%tcgen05-mma-bs D A B SF-A SF-B K BLOCK [BAR])).  Rules: the same block on both sides  >    (D-208-10); an f32 accumulator; M = 128, N 128 or 256 (B's scales come in 128-row atoms); K one  >    128-byte atom of codes (D-208-14).  Anything else goes to the earlier analyzer.


---
### DEFUN `ANALYZE-%TCGEN05-MMA-BS`
- **Args**: `(EXPR ENV CONTEXT LOCATION)`

  > Endeavour 208 phase 4.  (%tcgen05-mma-bs D A B SF-A SF-B K BLOCK [BAR]) -> the :mma node with :block.  >    The site gets its own tensor-memory scale columns: A's atoms-per-step x 4, then B's x 4 per 128-row  >    block (they count toward the 512, D-208-13).  Without BAR it is synchronous, as %tcgen05-mma.


---
### DEFUN `%208-PARAM-NAMES`
- **Args**: `(PARAMS)`

  > Endeavour 208 phase 4.  The names the def-function parameter form PARAMS answers to, downcased:  >    every symbol in it, each '_'-prefix of one (A_BYTE_SIZE -> a, a_byte, a_byte_size), and the  >    same with '-' for '_'.


---
### DEFUN `%208-BLOCK-BINDING`
- **Args**: `(B)`

  > Endeavour 208 phase 4.  When the let binding B is (X (make-scratch-matrix BLOCK (R K))) or the -ring  >    form, with BLOCK a def-microfloat-block: (values CODES-BINDING SCALES-BINDING ENTRY).  >      CODES-BINDING   (X (make-scratch-matrix uchar (R K/epb) ..)) -- the packed codes, K-major  >      SCALES-BINDING  (X--SCALES (make-scratch-matrix uchar (Q 512) ..)) -- R/128 x atoms-per-step  >                      512-byte scale atoms, row block j's atoms at j*atoms-per-step, and Q that count  >                      rounded up to EVEN: the hoist packs scratch tiles back to back, and a 512-byte  >                      tile would leave the next 128-byte-swizzled codes tile off its 1024-byte alignment  >      ENTRY           (X :info INFO :rows R :cols K :sf X--SCALES)  >    NIL for any other binding.  R must be a multiple of 128 (a scale atom covers 128 rows) and K one  >    128-byte atom of codes (D-208-14).


---
### DEFVAR `*208-RW-KERNEL*`

  > Endeavour 208 phase 4.  The kernel name (downcased string) whose source %208-rw is rewriting, for  >    its scale-layout declarations.


---
### DEFUN `%208-ACC-BINDING-ELEM`
- **Args**: `(B)`

  > Endeavour 208 phase 4.  When the let binding B makes a tcgen05 accumulator (or ring): (values SYM  >    ELEM), the accumulator's element as written.  NIL otherwise.


---
### DEFUN `%208-CHECK-BLOCK-ACCUMULATE`
- **Args**: `(FORM EA EB TILES)`

  > Endeavour 208 phase 4.  Rewrite-time rules of a block-scaled (tcgen05-accumulate-via-tile SHAPE D A B  >    ..) whose A and B are block tiles EA / EB: the same block, M = 128, N 128 or 256, K one atom of  >    codes, and an f32 accumulator when D's binding is in TILES (as (D :acc ELEM)).


---
### DEFUN `%208-PARSE-SCALE-LAYOUTS`
- **Args**: `(NAME PARAMS BODY)`

  > Endeavour 208 phase 4.  Records kernel NAME's (scale-layout S :of A :blocked-128x4) declarations from  >    the declare forms at the head of BODY in *208-scale-layouts*, refusing a malformed one, an unknown  >    layout, or a name that is not one of PARAMS.  Q1 (b): the kernel declares the layout; the host  >    provides it, and the generated hoist matches it.


---
### DEFUN `%208-RW`
- **Args**: `(FORM TILES)`

  > Endeavour 208 phase 4.  The block-tile source rewrite of FORM, TILES the block tiles in scope (see  >    the section header).  EQ-preserving.  TILES also carries the tcgen05 accumulator bindings, as  >    (D :acc ELEM), and the block rules whose inputs are literal are checked here, before pass 1.


---
### DEFUN `%208-REWRITE-BLOCK-KERNEL`
- **Args**: `(FORM)`

  > Endeavour 208 phase 4.  A def-function FORM with its scale-layout declarations recorded and, when it  >    holds block scratch tiles, its body rewritten (section header).  Any other FORM comes back EQ.


---
### DEFUN `%208-BLOCK-TILE-REF`
- **Args**: `(FORM TILES)`

  > Endeavour 208 phase 4.  When FORM is a block tile X or (ring-get X I) of TILES: (values ENTRY SF-FORM),  >    SF-FORM naming the matching scales tile (X--SCALES, or (ring-get X--SCALES I)).  Entries without  >    :info (accumulator bindings) are not block tiles.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\package.lisp`

## File: `C:\Users\cperk\Documents\crisp-man\src\parameters.lisp`

### DEFSTRUCT `PARAMETER-DEF`

  > Represents a function parameter with its type, kind, and metadata.  >    Replaces the legacy list format: (name type :kind kind ...)


---
## File: `C:\Users\cperk\Documents\crisp-man\src\reader.lisp`

### DEFVAR `*193-READ-FILE*`

  > Endeavour 193.  While crisp.main reads a .crisp file: (FILE-NAMESTRING . NEWLINE-OCTET-OFFSETS).  >    NIL otherwise, and the `(` reader then does nothing extra.


---
### DEFUN `%193-NEWLINE-OFFSETS`
- **Args**: `(PATH)`

  > Endeavour 193.  A vector of the octet offsets of every LF in the file at PATH.


---
### DEFUN `%193-LINE-OF`
- **Args**: `(OFFSET NEWLINES)`

  > Endeavour 193.  1-based line of octet OFFSET, given the LF offsets NEWLINES (sorted).


---
### DEFVAR `*193-ORIG-PAREN-READER*`

---
### DEFUN `%193-PAREN-READER`
- **Args**: `(STREAM CHAR)`

  > Endeavour 193.  The `(` reader macro, recording where each list came from while a .crisp file is  >    read (*193-read-file*).  FILE-POSITION is just past the `(`.


---
### DEFMACRO `%193-WITH-READ-FILE`
- **Args**: `((PATH) &BODY BODY)`

  > Endeavour 193.  Runs BODY with *193-read-file* bound for the .crisp file at PATH.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\semantic.lisp`

### DEFSTRUCT `CRISP-TYPE`

  > Represents a Crisp type.


---
### DEFSTRUCT `FUNCTION-SIGNATURE`

  > Represents the full signature of a Crisp function.


---
### DEFSTRUCT `GENERIC-FUNCTION-DEF`

---
### DEFSTRUCT `SEMANTIC-FUNCTION`

---
### DEFSTRUCT `SEMANTIC-RETURN`

---
### DEFSTRUCT `SEMANTIC-EXPLICIT-RETURN`

  > Represents an explicit (return ...) form.


---
### DEFSTRUCT `SEMANTIC-LITERAL`

---
### DEFSTRUCT `SEMANTIC-DEVICE-VEC-LITERAL`

  > Represents a ##(...) device vector literal.  >    VEC-TYPE is the full Crisp type symbol (e.g. 'float4).  >    ELEMENT-TYPE is the component type symbol (e.g. 'float).  >    WIDTH is the number of elements (2, 3, or 4).  >    ELEMENTS is a list of analyzed semantic nodes, one per element.


---
### DEFSTRUCT `SEMANTIC-PARAM`

---
### DEFSTRUCT `SEMANTIC-VAR-READ`

---
### DEFSTRUCT `SEMANTIC-ADD`

---
### DEFSTRUCT `SEMANTIC-SUB`

---
### DEFSTRUCT `SEMANTIC-MUL`

---
### DEFSTRUCT `SEMANTIC-DIV`

---
### DEFSTRUCT `SEMANTIC-SIN`

---
### DEFSTRUCT `SEMANTIC-COS`

---
### DEFSTRUCT `SEMANTIC-MMA-ACCUMULATE`

---
### DEFSTRUCT `SEMANTIC-EXP`

---
### DEFSTRUCT `SEMANTIC-LOG`

---
### DEFSTRUCT `SEMANTIC-LOG2`

---
### DEFSTRUCT `SEMANTIC-TAN`

---
### DEFSTRUCT `SEMANTIC-ASIN`

---
### DEFSTRUCT `SEMANTIC-ACOS`

---
### DEFSTRUCT `SEMANTIC-ATAN`

---
### DEFSTRUCT `SEMANTIC-POW`

---
### DEFSTRUCT `SEMANTIC-ATAN2`

---
### DEFSTRUCT `SEMANTIC-HW-OP`

---
### DEFPARAMETER `*HW-OP-SYMBOLS*`

  > Endeavour 170: the hardware-supported math op symbols (exported from :crisp.compiler and  >    imported into :crisp-language by src/package.lisp).


---
### DEFPARAMETER `*HW-INTERNAL-OP-SYMBOLS*`

  > Endeavour 170: INTERNAL hardware-op forms that only the autodiff emits (never exported).  >    (%hw-sat-interior R) => float mask, 1.0 where integer R lies STRICTLY inside its type's range.


---
### DEFSTRUCT `SEMANTIC-SHUFFLE`

  > A warp shuffle.  OP is :idx / :up / :down / :xor.  TYPE is the result type, which is  >    always the type of VALUE.  INDEX is the analyzed target-lane / delta / mask node.  WIDTH  >    is a RESOLVED POSITIVE INTEGER (segment width in lanes), never a node -- see above.


---
### DEFSTRUCT `SEMANTIC-LT`

---
### DEFSTRUCT `SEMANTIC-GT`

---
### DEFSTRUCT `SEMANTIC-LE`

---
### DEFSTRUCT `SEMANTIC-GE`

---
### DEFSTRUCT `SEMANTIC-EQ`

---
### DEFSTRUCT `SEMANTIC-NEQ`

---
### DEFSTRUCT `SEMANTIC-IF`

---
### DEFSTRUCT `SEMANTIC-SET!`

  > Represents a (set! ...) expression.


---
### DEFSTRUCT `SEMANTIC-STRUCT-MEMBER-UPDATE`

  > Represents updating a single member of a struct (creates a new struct value).


---
### DEFSTRUCT `SEMANTIC-AREF`

---
### DEFSTRUCT `SEMANTIC-ATOMIC-RMW`

  > Represents an atomic read-modify-write operation (atomic-add!, atomic-sub!, etc.).  > Returns the value at the location BEFORE the modification (fetch-and-op semantics).  > OP is a keyword: :add :sub :min :max :xchg, or :load / :store (endeavour 195).  > DELTA-NODE is the value to apply; nil is not used (inc!/dec! use a literal 1).  > Endeavour 195 (D-195-5): :load is atomic-load -- no delta, TYPE is the element type;  > :store is atomic-store! -- DELTA-NODE is the value stored, TYPE is void.  Neither is a  > read-modify-write: they lower to `load atomic` / `store atomic`.


---
### DEFSTRUCT `SEMANTIC-CAST`

  > Base struct for all cast operations.


---
### DEFSTRUCT `SEMANTIC-VALUE-CAST`

  > Represents a value-preserving cast (e.g., to-float).


---
### DEFSTRUCT `SEMANTIC-BITCAST`

  > Represents a bit reinterpretation cast (e.g., as-int).


---
### DEFSTRUCT `SEMANTIC-FP-TRUNCATE-CAST`

  > Represents a float-to-integer truncation cast.


---
### DEFSTRUCT `SEMANTIC-TRUNCATE`

  > Represents a truncate operation returning (quot rem).


---
### DEFSTRUCT `SEMANTIC-VALUES`

  > A multi-value producer: TYPE = list of the VALUE-NODES' types; codegen packs them into  >    an LLVM aggregate (get-llvm-return-type + insertvalue), indexed by the let mvb path.


---
### DEFSTRUCT `SEMANTIC-COOP-OP`

  > A SPIR-V cooperative-matrix op (Endeavor 133): fill / load / store.


---
### DEFSTRUCT `SEMANTIC-MAKE-C-HANDLE`

  > Allocates a local slot (alloca) that holds a pointer of HELD-TYPE; the node's  >    value is the slot's address (a c-handle, an addrspace-0 pointer). Pass it to a  >    foreign function expecting a void**; read it back with get-pointer.


---
### DEFSTRUCT `SEMANTIC-GET-POINTER`

  > Loads the held pointer out of a c-handle slot (the value a foreign function  >    wrote into it).


---
### DEFSTRUCT `SEMANTIC-CALL`

  > Represents a call to a user-defined function.


---
### DEFSTRUCT `SEMANTIC-FUNCALL`

  > Represents a 'funcall' form.


---
### DEFSTRUCT `SEMANTIC-LET`

  > Represents a (let ...) expression.


---
### DEFSTRUCT `SEMANTIC-EXTRACT-VALUE`

  > Represents extracting a single value from an aggregate (struct).


---
### DEFSTRUCT `SEMANTIC-INSERT-VALUE`

  > Represents inserting a single value into an aggregate (struct).


---
### DEFSTRUCT `SEMANTIC-STRUCT-CONSTRUCTION`

  > Represents constructing a struct instance e.g. (%construct-struct 'point ...).


---
### DEFSTRUCT `SEMANTIC-CT-ARRAY`

  > Represents construction of a (array T N) value from N scalar T values.  >    Used by marshall-tensor to assemble offset/strides/extents array fields.


---
### DEFSTRUCT `SEMANTIC-PROGN`

  > Represents a (progn ...) expression.


---
### DEFSTRUCT `SEMANTIC-WITH-PRECISION`

  > Endeavor 126 (pass 5): (with-precision (KEY) body...) — per-region precision.  >    Codegen dynamically binds *math-precision* to MODE over the body (unless  >    --force-math-precision locks it), so the body's FP ops carry the region's mode.  >    Value is the last body expression's value (like progn).


---
### DEFSTRUCT `SEMANTIC-TO-WORKGROUP-UNIFORM`

  > Represents a (to-workgroup-uniform ...) expression.


---
### DEFSTRUCT `SEMANTIC-TO-WARP-UNIFORM`

  > Represents a (to-warp-uniform ...) expression.


---
### DEFSTRUCT `SEMANTIC-SIZEOF`

  > Represents a sizeof(type) expression.


---
### DEFSTRUCT `SEMANTIC-GPU-BUILTIN`

  > Represents a GPU built-in function call (e.g. get-global-id, sync-workgroup).  >    BUILTIN-NAME is a keyword: :get-global-id, :sync-workgroup, etc.  >    DIMENSION is NIL for the 3D vector form, or 0/1/2 for the scalar-n form.  >    TYPE is the Crisp return type: 'ulong3, 'ulong, 'uint, or NIL (void).


---
### DEFSTRUCT `SEMANTIC-MAKE-ASYNC-BARRIER`

---
### DEFSTRUCT `SEMANTIC-SIGNAL`

---
### DEFSTRUCT `SEMANTIC-SPIRV-ASYNC-COPY`

---
### DEFSTRUCT `SEMANTIC-SPIRV-GROUP-WAIT`

---
### DEFSTRUCT `SEMANTIC-NVVM-CP-ASYNC-TILE-COPY`

---
### DEFSTRUCT `SEMANTIC-NVVM-CP-ASYNC-WAIT`

---
### DEFSTRUCT `SEMANTIC-NVVM-TMA-TILE-COPY`

---
### DEFSTRUCT `SEMANTIC-NVVM-TMA-WAIT`

---
### DEFSTRUCT `SEMANTIC-CP-ASYNC-COPY-ELEM`

---
### DEFSTRUCT `SEMANTIC-CP-ASYNC-COMMIT`

---
### DEFSTRUCT `SEMANTIC-MAKE-VIEW`

  > Represents a make-cell/vector/matrix/tensor view construction.  >    Creates a new Storage Handle that reinterprets an existing one.  >    No memory allocation occurs — only a new struct value is built.  >    Fields:  >      type        — result type, e.g. (tensor int 1 :global :read-write :compact)  >      source-node — semantic node for the source storage handle  >      element-type — new element type symbol (e.g. int, float, short)  >      rank        — N: 0=cell, 1=vector, 2=matrix, N=tensor  >      offset      — element offset (non-negative integer, default 0)  >      offset-node — Endeavor 138: a semantic node for a RUNTIME element offset.  When non-NIL it  >                    OVERRIDES `offset` (which is compile-time only, via %mv-eval-integer).  This is  >                    what makes (ring-get ring i) work for a runtime i: a ring slot is just a view  >                    of the ring tensor bumped by i * slot-elems.  >      length      — explicit length (integer) or NIL for auto-compute (vectors only)  >      extents     — list of N integers (matrix/tensor); NIL for cell/auto-vector  >      strides     — explicit strides list or NIL (computed from extents/major)  >      major       — :row or :col (make-matrix only; default :row)  >      source-location


---
### DEFSTRUCT `SEMANTIC-STRIDE-VIEW`

  > A view into an existing 2D tensor with stride/extent/offset computed at runtime.  >    Used for: transpose (swaps row/col dimensions), col (extract 1D column slice),  >    row (extract 1D row slice).  >    Fields:  >      op           — :transpose, :col, or :row  >      source-node  — semantic node for the 2D source matrix  >      index-node   — semantic node for the column/row index (NIL for transpose)  >      type         — result type list, e.g. (tensor int 2 :global :read-write :strided)  >      source-location


---
### DEFSTRUCT `SEMANTIC-DOTIMES`

  > Represents (dotimes (var limit [stride]) body...).  >    var is bound to 0, stride, 2*stride, ... while var < limit.  >    stride-node is NIL when the stride was omitted (emit constant 1).  >    UNROLL (endeavour 180) is the loop's unroll request, from a (declare (unroll ...)) at the head  >    of its body: NIL (none), (:count N), (:full), (:disable) or (:stream BYTES) -- the  >    loop-vector-stride default, whose factor the codegen picks per target from the element size.  >    Always returns void.


---
### DEFSTRUCT `SEMANTIC-LOOP-VARIANT`

  > Endeavour 172: a dotimes-family loop other than dotimes itself.  >    KIND is one of :dec-times :dec-by-factor :multiply :power-up :power-down.  >    Inherited slots: LIMIT-NODE is N (or the limit), STRIDE-NODE the dec-times stride (NIL = 1).  >    INIT-NODE is the multiply start (NIL = 1), FACTOR-NODE the factor (NIL = 2).  >    VAR-TYPE is the loop variable's type: N's type.


---
### DEFSTRUCT `SEMANTIC-WHILE`

  > Represents (while condition body...).  >    Returns void.


---
### DEFSTRUCT `SEMANTIC-RETURN-FROM-LOOP`

  > Represents (return-from-loop): leave the innermost lexically enclosing dotimes-family loop.  >    Endeavour 184.  Takes no value and yields none (type void).


---
### DEFSTRUCT `SEMANTIC-ATOMIC-CAS`

  > Represents (atomic-cas! location expected desired).  > Returns the value at the location BEFORE the attempt (see the header for why not a boolean).


---
### DEFSTRUCT `SEMANTIC-STORE-PAIR`

  > Endeavour 197.  (%store-pair P0 P1 LO HI): LO and HI stored as ONE <2 x T> store at P0's element  >    address, aligned to two elements.  Only legal under a (%pair-ok-p P0 P1) guard -- the lowering  >    that emits it always puts it there.  P1 is analysed only for the fallback (see the analyzer).


---
### DEFSTRUCT `SEMANTIC-PAIR-OK-P`

  > Endeavour 197.  (%pair-ok-p P0 P1) -> int 1 when P1's address is exactly one element past P0's AND  >    P0 is aligned to two elements, else 0.  Address arithmetic on the two element pointers, so it  >    covers the strides and the tensor's base offset without either being visible to Crisp.


---
### DEFSTRUCT `SEMANTIC-STORE-RUN`

  > Endeavour 215.  (%store-run P0 .. Pn-1 V0 .. Vn-1): the n values stored as 16-byte vector stores from  >    P0's element address.  Only legal under a (%run-ok-p P0 P1) guard -- the lowering that emits it  >    always puts it there.  Includes semantic-store-pair (PLACE-NODE = P0, LO-NODE / HI-NODE = V0 / V1,  >    ELEM-BYTES), so every etypecase that knows the 197 node knows this one; VALUE-NODES holds all n.


---
### DEFSTRUCT `SEMANTIC-RUN-OK-P`

  > Endeavour 215.  (%run-ok-p P0 P1) -> int 1 when P1's address is exactly one element past P0's (so the  >    row's stride is 1 and any run from P0 is contiguous) AND P0 is 16-byte aligned, else 0.  Includes  >    semantic-pair-ok-p; only its alignment mask differs.


---
### DEFSTRUCT `SEMANTIC-WGMMA-TMA-STORE`

  > Endeavour 199.  (store-tile-at (to-half D) C (ROW COL) :via :tma): the m64xN wgmma accumulator D,  >    converted to 16 bits, written to C at (ROW COL) through staging shared memory and TMA stores.


---
### DEFSTRUCT `SEMANTIC-TCGEN05-OP`

  > Endeavour 208.  One tcgen05 operation.  OP is :mma, :commit, :ld, :fence-after or :fence-before.  >    ARGS are the child nodes; PLIST holds the compile-time facts the lowering needs (shape, element,  >    issuing warp, the synchronous site's mbarrier index, the tensor-memory column chunk).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\session.lisp`

### DEFSTRUCT `COMPILER-SESSION`

  > Holds the state for a single compilation session or pass.


---
### DEFSTRUCT `COMPILER-CONTEXT`

  > Holds the mutable state for the current analysis pass, replacing global variables.


---
### DEFVAR `*COMPILER-SESSION*`

  > The active compiler session state. Bound dynamically during compilation passes.


---
### DEFVAR `*COMPILER-CONTEXT*`

  > The active analysis context context. Bound dynamically during compilation passes.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\specials.lisp`

## File: `C:\Users\cperk\Documents\crisp-man\src\struct-definitions.lisp`

### DEFSTRUCT `CRISP-STRUCT-DEFINITION`

  > Stores the definition of a user-defined struct.


---
### DEFSTRUCT `BRAND-DEFINITION`

  > Stores the definition of a branded type declared inside a struct/record.


---
### DEFSTRUCT `TYPE-NODE`

  > Represents a type in the derivation hierarchy (DAG).  >    Used for both 'real' types (scalars, structs) and derived types.


---
### DEFSTRUCT `TEMPLATE-DATA`

  > Stores the definition of a template function.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\structs.lisp`

### DEFUN `%STRUCT-NATIVE-ALIGNMENT`
- **Args**: `(STRUCT-NAME)`

  > Returns the native scalar alignment of a struct: the maximum alignment of  >    all its runtime members (recursively resolved).  This is the struct's  >    own alignment requirement under native scalar layout rules.


---
### DEFUN `GET-NATIVE-BASE-ALIGNMENT`
- **Args**: `(TYPE-SPEC)`

  > Returns the base alignment (in bytes) for TYPE-SPEC under native scalar rules.  >    Scalars: natural size.  Arrays: element alignment.  Structs: max member alignment.


---
### DEFUN `GET-NATIVE-SIZE`
- **Args**: `(TYPE-SPEC)`

  > Returns the size (in bytes) of TYPE-SPEC under native scalar rules.  >    Arrays: N * elem-size (compact, no per-element 16-byte padding).  >    Structs: total-size as recorded (compact layout).  Scalars: natural size.


---
### DEFUN `CALCULATE-NATIVE-PADDING`
- **Args**: `(CURRENT-OFFSET ALIGNMENT)`

  > Calculates padding needed to reach the next alignment boundary.


---
### DEFUN `COMPUTE-NATIVE-LAYOUT`
- **Args**: `(MEMBERS)`

  > Computes native scalar layout for a struct.  >    Members are placed at their natural alignment boundaries (same as before).  >    Total struct size is padded to the struct's overall alignment, which equals  >    the maximum alignment of any member — NOT to 16.  >    Returns (values expanded-members total-size).


---
### DEFVAR `*STRUCT-NAME-PREFIX*`

---
### DEFPARAMETER `*RECORD-DEFINITIONS*`

---
### DEFUN `ENSURE-STRUCT-LLVM-TYPE`
- **Args**: `(NAME)`

  > Ensures the LLVM struct type exists for the given struct name.  >    Handles forward declarations and recursion.


---
### DEFUN `FIND-STRUCT-DEFINITION-BY-NAME`
- **Args**: `(NAME-OR-SYMBOL)`

  > Robustly finds a struct definition by symbol or name string, ignoring package.  >    Endeavour 224: a template instance list, e.g. (complex float), finds its instance  >    (COMPLEX_FLOAT) through %224-struct-instance-symbol; before, any list returned NIL.


---
### DEFUN `COMPUTE-RECORD-LAYOUT`
- **Args**: `(MEMBERS)`

  > Computes layout for records (virtual, no padding).


---
### DEFUN `LOOKUP-STRUCT-DEFINITION`
- **Args**: `(TYPE-NAME)`

  > Looks up a struct definition, handling derived types and package issues.  >    Returns the struct definition or NIL if not found.  >   >    This function:  >    1. Resolves derived types to their base type using get-type-base  >    2. Tries package-agnostic lookup (current package, then :crisp-language)  >    3. Works for both structs and records (both stored in *crisp-structs*)


---
### DEFUN `%CANONICALIZE-RECORD-HANDLE-MEMBERS`
- **Args**: `(MEMBERS)`

  > 206: a record member whose type is a storage handle, alias or not, gets its canonical tensor spec.


---
### DEFUN `REGISTER-STRUCT-DEFINITION`
- **Args**: `(NAME MEMBERS &OPTIONAL (CATEGORY STRUCT))`

  > Registers a struct or record definition in the global registry.  >    Extended: for records, validates that no (array T N) member has N > 16.  >    Endeavour 206: a record member may be a storage handle, named by an alias or not.


---
### DEFUN `FINALIZE-STRUCT-DEFINITIONS`

  > Iteratively attempts to register pending structs. Errors if a cycle or unknown type persists.


---
### DEFUN `PARSE-STRUCT-MEMBER-SPEC`
- **Args**: `(SPEC)`

  > Parses a struct member specification.  >    Supports (name type) and (name type :c-t [value]).


---
### DEFUN `%SPLIT-CT-PROPS-ARGS`
- **Args**: `(ARGS)`

  > Splits a %construct-struct argument list at the :%ct-props marker that  >    validate-and-reorder-struct-args appends for a struct whose compile-time members have no  >    default (ADV-018).  Returns (values runtime-args ct-plist); CT-PLIST is NIL when absent.


---
### DEFUN `%MEMBER-ACCESS-STRUCT-NAME`
- **Args**: `(OBJ-TYPE)`

  > Returns the struct/record NAME behind OBJ-TYPE for member access: OBJ-TYPE itself when  >    it is a symbol naming a struct; the head of a c-t-qualified type (NAME :k v ...); and the  >    same after resolving a def-type alias, e.g. (def-type fast-cfg (my-cfg :exec :fast)).  >    Returns OBJ-TYPE unchanged when none of those apply, so callers' errors still name it.


---
### DEFUN `VALIDATE-AND-REORDER-STRUCT-ARGS`
- **Args**: `(STRUCT-NAME DEFINED-MEMBERS ARGS)`

  > Validates and reorders keyword arguments for a struct constructor macro.


---
### DEFUN `%SOA-MEMBER-SIZE-ALIGN`
- **Args**: `(TYPE)`

  > Endeavour 222: (values size align) in bytes of a soa-vector member TYPE.  >    A small vector takes its LLVM alloc size -- the store size rounded up to a power of two  >    (float3 = 16, half3 = 8) -- and is aligned to it; this is the stride view indexing uses.  >    A scalar takes its native size and alignment.


---
### DEFUN `%SOA-LAYOUT-PLAN`
- **Args**: `(STRUCT-NAME)`

  > Endeavour 222 (D1): the SoA layout plan of STRUCT-NAME, one plist per runtime member in  >    declaration order: (:name N :size BYTES :align BYTES :pad-p BOOL).  :pad-p is NIL when the  >    member's array start is already aligned for ANY pitch -- every earlier member's size is a  >    multiple of this member's alignment -- so the aligning-up arithmetic can be left out.  >    The one source for %soa-field-layout (numbers) and %soa-layout-form (a Crisp form).


---
### DEFUN `%SOA-FIELD-LAYOUT`
- **Args**: `(STRUCT-NAME PITCH)`

  > Endeavour 222 (D1, D5): the SoA layout of STRUCT-NAME for field arrays of PITCH elements.  >    Returns (values FIELD-STARTS FOOTPRINT), in bytes from the (16-byte aligned) block base:  >    the arrays in declaration order, each aligned up to its member's natural alignment, and the  >    footprint = the end of the last array.  Numeric twin of %soa-layout-form; both read  >    %soa-layout-plan, so footprint~, the (x~ sv) field view and the hoisting code agree.


---
### DEFUN `%SOA-ULONG-LITERAL`
- **Args**: `(N)`

  > Endeavour 222: the Crisp ulong literal symbol for the non-negative integer N (e.g. 4UL).  >    Typed literals are parsed by symbol name, so the package does not matter; crisp.compiler is  >    used so that nothing is minted in crisp-language.


---
### DEFUN `%SOA-LAYOUT-FORM`
- **Args**: `(STRUCT-NAME PITCH-FORM &OPTIONAL MEMBER)`

  > Endeavour 222 (D1): a Crisp form computing, in bytes from the soa block base, the start of  >    MEMBER's array (a member name, compared by name) -- or, with no MEMBER, the footprint (the end  >    of the last array) -- for field arrays of PITCH-FORM elements (a ulong Crisp expression).  >    Each start is the previous end aligned up, (* (/ (+ end a-1) a) a), only where  >    %soa-layout-plan says it is needed.  Signals crisp-compiler-error for an unknown MEMBER.


---
### DEFUN `%SOA-FIND-MEMBER`
- **Args**: `(STRUCT-NAME MEMBER-NAME)`

  > Endeavour 222: the runtime member spec (name type ...) of STRUCT-NAME whose name is  >    MEMBER-NAME (compared by name), or NIL.


---
### DEFUN `%SOA-MEMBER-VIEW-FORM`
- **Args**: `(SV-FORM STRUCT-NAME ADDR ALIGN MEMBER-NAME)`

  > Endeavour 222 (D2): a Crisp form building the field array of MEMBER-NAME of the soa-vector  >    SV-FORM (element STRUCT-NAME, address space ADDR, align ALIGN) as a 1-D tensor view over the  >    soa-vector's parent storage.  :strided stays :strided (stride = stride~); :compact and  >    :compact-offset give :compact-offset.  The view's offset, in elements of the member type, is  >    (offset~ + field start at pitch~) / member size + start~; extent and length are length~.  >    SV-FORM is evaluated more than once: it must be free of side effects (a variable, usually).


---
### DEFUN `%224-INSTANCE-MANGLED-STRING`
- **Args**: `(HEAD PARAMS)`

  > Endeavour 224: the name mangle-template-struct-name gives the instance HEAD PARAMS, as a  >    string -- POINT (FLOAT) -> "POINT_FLOAT", nested instances mangled the same way.  Pure: it  >    records no BUG 186 tokens and interns nothing.


---
### DEFUN `%224-STRUCT-INSTANCE-SYMBOL`
- **Args**: `(TYPE)`

  > Endeavour 224: the registered struct symbol TYPE denotes.  A symbol is returned unchanged.  A  >    template instance list (NAME P1 ...), e.g. (complex float), returns its mangled instance  >    symbol (COMPLEX_FLOAT) when that instance is registered in *crisp-structs* (by gen- or by  >    use), else NIL.  Anything else is NIL.  Pure: unlike mangle-template-struct-name it records  >    no BUG 186 tokens and interns nothing, so a lookup cannot change state.


---
### DEFUN `%224-AOS-STRUCT-LAYOUT`
- **Args**: `(STRUCT)`

  > Endeavour 224: (values ROWS SIZE) for STRUCT under natural (C) layout -- ROWS one  >    (member-name type size offset) per member, SIZE the struct's size rounded up to its largest  >    alignment -- when every member is a scalar (float or integer).  NIL otherwise.


---
### DEFUN `%224-AOS-PARTS`
- **Args**: `(TYPE)`

  > Endeavour 224: when TYPE is a vector / tensor (list form or mangled TENSOR_... name) whose  >    element is a registered struct S (a symbol or a template instance list) with scalar members only,  >    returns (list S ADDR RANK) -- S the struct symbol, ADDR a keyword, RANK an integer.  Else NIL.


---
### DEFUN `%224-AOS-MEMBER-ROW`
- **Args**: `(STRUCT MEMBER-NAME)`

  > Endeavour 224: the (member-name type size offset) layout row of MEMBER-NAME in STRUCT, by name.


---
### DEFUN `%224-AOS-ALIGN`
- **Args**: `(TYPE)`

  > Endeavour 224: the :align keyword (:compact, :compact-offset or :strided) of the vector / tensor  >    TYPE (list form or mangled TENSOR_... name), or NIL when it cannot be read.  Parsed as  >    %224-aos-parts parses TYPE.


---
### DEFUN `%224-AOS-MEMBER-VIEW-FORM`
- **Args**: `(V-FORM STRUCT ADDR MEMBER-NAME &OPTIONAL ALIGN)`

  > Endeavour 224: a Crisp form building member MEMBER-NAME's field view of the rank-1 AoS vector  >    V-FORM (element STRUCT, address space ADDR): a (tensor F 1 ADDR :strided :last) over the same  >    storage, offset (offset*sizeof(S) + off(m)) / size(F) and stride stride*sizeof(S)/size(F), in  >    elements of F; extent and length are V's.  V-FORM is evaluated more than once: it must be free  >    of side effects (a variable, usually).  >    ALIGN is V's :align.  A :compact V's offset and stride are ignored by ~ (0 and 1), so its view's  >    offset and stride are LITERALS -- no index arithmetic survives -O3; :compact-offset reads V's  >    offset with a literal stride; :strided (or NIL) reads both.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\templates.lisp`

### DEFVAR `*PARTIAL-TEMPLATE-INSTANTIATIONS*`

  > Maps template name symbols to lists of partial instantiation plists.  >    Each plist has keys:  >      :partial-mangled-name - symbol for the partial concrete type (e.g. FAKE-CELL_INT)  >      :data-members         - ordered data-member specs (excluding brand forms)


---
### DEFUN `REGISTER-TEMPLATE`
- **Args**: `(NAME PARAMS CONSTRAINTS BODY SIGNATURE)`

  > Registers a new template definition.


---
### DEFMACRO `TEMPLATE-INSTANTIATION`
- **Args**: `(FORM)`

  > Identity macro to allow top-level template instantiation logic to be visible to the compiler  >    walker (visit-toplevel-form), preventing 'undefined function' errors.


---
### DEFUN `REORDER-TEMPLATE-ARGS-FROM-KEYWORDS`
- **Args**: `(ARGS PARAM-NAMES)`

  > Helper to convert keyword args to positional loop for template constructors.


---
### DEFMACRO `WITH-TEMPLATE-TYPE`
- **Args**: `(PARAMS &BODY BODY)`

  > Defines templates for the enclosed forms.


---
### DEFUN `STRIP-KEYWORD-LABELS`
- **Args**: `(TYPE-LIST TEMPLATE-PARAMS)`

  > Strips keyword LABEL pairs from a type specifier list, keeping keyword VALUES.  >    A keyword is treated as a label (and stripped) only when the element following  >    it is a template parameter.  Keyword values (concrete types like :global) are kept.  >    e.g. (fake-cell T :address-space addr :access acc) with params (T addr acc)  >         => (fake-cell T addr acc)  >    But  (cell T :global :read-write) with params (T)  >         => (cell T :global :read-write)  -- :global and :read-write are values, kept.


---
### DEFUN `GET-TEMPLATE-SIGNATURE`
- **Args**: `(NAME CONCRETE-TYPES)`

  > Returns the specialized signature for a template.


---
### DEFUN `NORMALIZE-TEMPLATE-SIG-TYPE`
- **Args**: `(TYPE)`

  > Converts (function ...) specs to (:function-type ...) structs for matching.


---
### DEFUN `%SOA-CANONICAL-TEMPLATE-SIG`
- **Args**: `(SIG)`

  > Endeavour 222: a template signature type (soa-vector S :address-space A :align L) in its  >    canonical positional form (soa-vector S A L) -- the shape an unmangled soa-vector argument type  >    has, so match-template-arg can infer S.  Any other SIG is returned unchanged.


---
### DEFUN `MATCH-TEMPLATE-ARG`
- **Args**: `(RAW-SIG-TYPE ARG-TYPE INFERENCE-MAP TEMPLATE-PARAMS)`

  > Recursively matches sig-type against arg-type, updating inference-map.  >    FIX: Resolves type aliases (e.g., FC-INT -> (FAKE-CELL INT ...)) before matching  >    list structures, so def-type aliases work with template inference.  >    Endeavour 222: a soa-vector signature is matched in its canonical positional form.


---
### DEFUN `MATCH-LIST-STRUCTURE`
- **Args**: `(SIG-LIST ARG-LIST INFERENCE-MAP TEMPLATE-PARAMS)`

---
### DEFUN `MATCH-FUNCTION-SIGNATURE`
- **Args**: `(PATTERN-SIG CONCRETE-SIG INFERENCE-MAP TEMPLATE-PARAMS)`

---
### DEFVAR `*EXPLICIT-INSTANTIATION-NAMES*`

  > Explicit override name (string) -> (template-name . substitutions) of the instantiation that  >    claimed it in this compilation.  ADV-019.


---
### DEFUN `INITIALIZE-TEMPLATES`

  > Initializes the template system and hooks into the compiler.  >    Extended to register ARRAY as a built-in arity-2 form for unmangle support.


---
### DEFUN `INSTANTIATE-TEMPLATE`
- **Args**: `(NAME-OR-TMPL CONCRETE-TYPES &OPTIONAL OVERRIDE-NAME)`

  > Generates the specialized code for a template.   >    name-or-tmpl can be a symbol (name) or a template-data struct.  >    override-name: If provided (string or symbol), renames the generated function/kernel.


---
### DEFUN `%INSTANTIATE-STRUCTURE-TEMPLATE`
- **Args**: `(NAME BODY SUBSTITUTIONS CONCRETE-TYPES)`

  > Instantiates a struct template with the given substitutions and concrete types.  >    For incomplete templates (those with :c-t fields lacking a default value), stores  >    partial instantiation info in *partial-template-instantiations* and installs a CL  >    macro for MAKE-X%DISPATCH so dispatch can complete the type at call-site expansion.  >    For complete templates, generates the wrapper def-function and registers the overload  >    as before.


---
### DEFUN `%DISPATCH-INCOMPLETE-TEMPLATE`
- **Args**: `(TEMPLATE-NAME ALL-ARGS)`

  > Called at CL macro expansion time when MAKE-X%DISPATCH expands for an incomplete  >    struct template. Maps positional args back to keyword args and calls the partial  >    struct's constructor with all values (including the required incomplete CT ones).  >    Returns a direct constructor call whose result type is the partial mangled type  >    (e.g. FAKE-CELL_INT), preserving correct arity for template function resolution.


---
### DEFUN `%ENUMERATIONS-CONTAINING-KEYWORD`
- **Args**: `(KW)`

  > Returns the names of every registered def-enumeration whose members include KW.


---
### DEFUN `%KEYWORD-LITERAL-TYPE->ENUM`
- **Args**: `(TYPE)`

  > Maps a keyword literal's singleton type (keyword :k) to the enumeration that contains :k  >    (ADV-005).  Any other TYPE is returned unchanged.  Signals a crisp-compiler-error when :k  >    belongs to no enumeration, or to several -- the template parameter cannot be inferred.


---
### DEFUN `%INSTANTIATE-CALLABLE-TEMPLATE`
- **Args**: `(NAME BODY SUBSTITUTIONS OVERRIDE-NAME)`

  > Builds the instantiated (progn (def-X NAME ...)) for a callable template, renamed to  >    OVERRIDE-NAME when one is given.  ADV-019: an explicit name may be reused only by the SAME  >    instantiation (same template, same substitutions -- macroexpansion legitimately repeats);  >    a different instantiation under a name already claimed in this compilation is an error,  >    since codegen would otherwise silently keep only the last one.


---
### DEFUN `%UNWRAP-FUNCTION-SIGNATURE`
- **Args**: `(RAW-SIG)`

  > Helper: Unwraps (FUNCTION ...) wrapper if present.


---
### DEFUN `%INFER-FROM-SINGLE-TEMPLATE`
- **Args**: `(TMPL ARGUMENT-TYPES)`

  > Helper: Attempts to infer template types for a single template.  > Returns NIL on failure, or (list template-data concrete-types) on success.  > Extended: HOF-type sig-params are allowed to fail matching when all template  > parameters have already been inferred from earlier arguments.


---
### DEFUN `TRY-INFER-TEMPLATE-TYPES`
- **Args**: `(NAME ARGUMENT-TYPES)`

  > Attempts to infer template parameters for 'name' given 'argument-types'.  >    Returns a LIST OF LISTS of (template-data concrete-types).


---
### DEFUN `%RESOLVE-TEMPLATE-NAME`
- **Args**: `(NAME)`

  > Helper: Resolves constructor names (MAKE-POINT, MAKE-POINT%DISPATCH) to base struct names.


---
### DEFUN `%SHOULD-INSTANTIATE-TEMPLATE`
- **Args**: `(KEY STATUS IS-COMPILING)`

  > Helper: Determines if a template should be instantiated based on cache status.  >    Returns T if instantiation should proceed, NIL otherwise.


---
### DEFUN `ENSURE-TEMPLATE-INSTANTIATION`
- **Args**: `(NAME EXPLICIT-ARG-TYPES COMPILER-CALLBACK)`

  > Called by the compiler to auto-instantiate templates.  >    compiler-callback is (lambda (form location) ...).  >    Fixed: is-compiling now uses *compiler-session* instead of boundp on symbol-macro.  >    ADV-005: a keyword literal's singleton type (keyword :k) stands for the enumeration that  >    holds :k (see %keyword-literal-type->enum).


---
### DEFMACRO `MAKE-STRUCTURE-TEMPLATE-INSTANCE`
- **Args**: `(TEMPLATE-NAME CONCRETE-TYPES &REST CTOR-ARGS)`

  > Instantiates the struct template ensuring definitions exist, then calls the constructor.


---
### DEFUN `%224-WRAPPER-HAS-CT-PARAMS-P`
- **Args**: `(FORM)`

  > Endeavour 224: T when the constructor wrapper def-function FORM has a compile-time (:c-t)  >    parameter -- one that cannot be an LLVM parameter, so the wrapper must not be compiled.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\type-checker.lisp`

### DEFUN `GET-PROMOTED-TYPE`
- **Args**: `(TYPE-A-NAME TYPE-B-NAME)`

  > Determines result type of binary operation with alias resolution.  >    Now uses type derivation hierarchy (DAG) for promotion rules.  >    Cross-package same-name fix: device vector types like USHORT2 may be interned in  >    :crisp-language or :crisp.compiler depending on the code path; treat same symbol-name  >    as the same type after alias resolution.


---
### DEFUN `TYPES-COMPATIBLE-P`
- **Args**: `(ARG-TYPE PARAM-TYPE)`

  > Checks if an argument type is compatible with a parameter type.  >    ADV-018: a c-t-qualified struct value (NAME :k v ...) fits a parameter of the bare,  >    polymorphic NAME (see %ct-qualified-arg-fits-bare-param-p).


---
### DEFUN `TYPES-LIST-COMPATIBLE-P`
- **Args**: `(ARG-TYPES PARAM-TYPES)`

  > Checks if a list of argument types is compatible with a list of parameter types.


---
### DEFUN `%219-BOOL-PARAM-HINT`
- **Args**: `(OP ARG-TYPES)`

  > Endeavour 219 (D-219-3): when an overload of OP fails ONLY because an integer argument meets a bool  >    parameter, the sentence explaining it (int -> bool is never implicit).  NIL otherwise.


---
### DEFUN `RESOLVE-BEST-SIGNATURE`
- **Args**: `(OP EXPLICIT-ARG-TYPES CONTEXT)`

  > Finds the best matching function signature for the given operator and argument types.  >    Attempts template instantiation if no immediate match is found.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\types\brand.lisp`

### DEFVAR `*BRAND-INSTANCE-CACHE*`

  > Per-function cache mapping (brand-name . variable-identity) to a gensym'd  >    instance-specific type name. Cleared at the start of each function compilation.


---
### DEFVAR `*BRAND-CACHE-LAST-FUNCTION*`

  > The name of the function for which the brand instance cache was last cleared.


---
### DEFVAR `*BRAND-INSTANCE-TYPES*`

  > Maps gensym brand-instance type names (created by resolve-brand-type) to  >    the brand-name they instantiate.  Consulted by resolve-dominance to block  >    cross-instance arithmetic and to preserve instance types in arithmetic  >    with the brand's base type.  >    Cleared alongside *brand-instance-cache* in initialize-compiler.


---
### DEFUN `BRAND-ACTIVE-P`
- **Args**: `(BRAND-DEF)`

  > Returns T if the given brand should be actively enforced in the current compilation.  >    A brand is active when :enforce is :always, or when :enforce is :diff  >    and *differentiate-p* is set.


---
### DEFUN `IS-BRAND-TYPE-P`
- **Args**: `(TYPE-NAME)`

  > Returns the brand-definition if TYPE-NAME is a registered brand, NIL otherwise.


---
### DEFUN `PARSE-BRAND-DECLARATION`
- **Args**: `(BRAND-FORM)`

  > Parses a brand declaration form: (brand name base-type :subst mode &optional :enforce mode).  >    Returns a brand-definition struct.


---
### DEFUN `REGISTER-BRAND-DEFINITION`
- **Args**: `(STRUCT-NAME BRAND-FORM)`

  > Registers a brand declaration from within a struct definition.  >    When the brand is active: registers as a derived type in the DAG.  >    When inactive: registers as a type alias (transparent erasure).  >    Parameterized brands (base type varies across template specializations,  >    and the brand is NOT used as a concrete struct member type) skip global  >    registration and are resolved lazily per-owner.  >    Brands that conflict in base type AND appear as a concrete struct member  >    in the existing owner are always an error (cannot be parameterized).  >   >    Non-symbol base types (e.g., compound types like (POINT INT)) are silently  >    skipped: they cannot be registered in the type DAG.


---
### DEFUN `RESOLVE-BRAND-TYPE`
- **Args**: `(BRAND-NAME VAR-REF &OPTIONAL BASE-TYPE)`

  > Resolves a branded type for a specific variable instance.  >    Returns a gensym'd type name unique to (brand-name, var-ref [, base-type]).  >   >    When BASE-TYPE is supplied the gensym is registered as a :descendant of  >    BASE-TYPE directly.  BASE-TYPE is first normalized against the type registries  >    to handle package mismatches: unmangle-template-struct-name creates symbols in  >    crisp.compiler (the cell type's package) while user structs are stored in  >    crisp-language (Fix D reads source files in that package).  A name-based scan  >    of *type-derivation-graph* then *crisp-structs* finds the canonical symbol.  >   >    When BASE-TYPE is NIL, the gensym is registered as a :descendant of  >    brand-name (original behaviour, used by fake-cell / template brands).  >   >    In all cases the gensym is stored in *brand-instance-types* under brand-name  >    so that resolve-dominance can block cross-instance arithmetic.


---
### DEFUN `VALIDATE-DEPENDENT-BRAND-TYPES`
- **Args**: `(DECLARE-FORMS ENV)`

  > Verifies that any parameters typed as (brand var) refer to a valid owner parameter.  >    Scans the raw declarations to find dependencies that parse-type-specifier might have flattened.  >    Supports shared brands (same brand name defined on multiple structs).  >    Uses find-brand-for-owner for alias resolution (e.g., FC-INT -> FAKE-CELL_INT_GLOBAL_READ-WRITE).


---
### DEFUN `%FIND-BRAND-OWNER-VAR`
- **Args**: `(BRAND-NAME SIG-PARAMS ARG-NODES)`

  > Finds the actual argument variable for the parameter that owns the brand instance.  >    Handles shared brands by checking if any parameter's type is a registered owner  >    for the given BRAND-NAME. Uses find-brand-for-owner for alias resolution.


---
### DEFVAR `*PARAMETERIZED-BRAND-NAMES*`

  > Set of brand names whose base type varies across template specializations.  >    These brands skip global type registration and are resolved lazily per-owner.


---
### DEFUN `RESOLVE-OWNER-TYPE-TO-MANGLED`
- **Args**: `(TYPE-SPEC)`

  > Resolves a type specifier (which may be an alias like FC-INT) to its  >    canonical mangled form (like FAKE-CELL_INT_GLOBAL_READ-WRITE).  >    Used for looking up per-owner brand definitions.


---
### DEFUN `FIND-BRAND-FOR-OWNER`
- **Args**: `(BRAND-NAME OWNER-TYPE)`

  > Looks up a brand definition for the given brand name and owner type.  >    Resolves type aliases (e.g., FC-INT -> FAKE-CELL_INT_GLOBAL_READ-WRITE)  >    before lookup.


---
### DEFUN `RESOLVE-PARAMETERIZED-BRAND-IN-ENV`
- **Args**: `(BRAND-SPEC ENV)`

  > Resolves a parameterized brand application (brand-name var-ref) using  >    the function environment. Returns the concrete base type for the brand  >    based on the variable's owner type.  >    For inactive brands, returns the base type directly (transparent).  >    For active brands, returns the base type (instance differentiation  >    happens later in analyze-function-call).


---
## File: `C:\Users\cperk\Documents\crisp-man\src\types\definitions.lisp`

### DEFSTRUCT `ENUMERATION-DEF`

---
## File: `C:\Users\cperk\Documents\crisp-man\src\types\hierarchy.lisp`

### DEFVAR `*TYPE-DERIVATION-GRAPH*`

  > Maps type-name (symbol) -> type-node for all types (real and derived).


---
### DEFUN `INITIALIZE-TYPE-HIERARCHY`

  > Initializes the type derivation graph.  >    User-defined derived types will be added via def-derived-type.  >    Built-in numeric types use the existing size-based promotion system -- except BOOL (endeavour 219,  >    D-219-3): a bool widens to int / uint / long / ulong (C's rule) and nothing widens to bool, so an  >    int passed to a bool parameter is a type error while a comparison passed to an int one is fine.


---
### DEFUN `CREATE-NUMERIC-HIERARCHY`
- **Args**: `(TYPE-NAMES)`

  > Creates a linked hierarchy of numeric types.  >    type-names should be ordered from most specific to most general.  >    Example: '(char short int long) creates char -> short -> int -> long.


---
### DEFUN `IS-SUBSTITUTABLE-FOR?`
- **Args**: `(SOURCE-TYPE TARGET-TYPE)`

  > Returns T if SOURCE-TYPE can be used where TARGET-TYPE is expected.  >    This is the fundamental 'Can I put peg A in hole B?' check.  >   >    Algorithm:  >    - If types are equal, return T  >    - Walk UP from source through ancestors to find target  >    - Handles cycles (from :equal relationships) via visited tracking


---
### DEFUN `%STRUCT-HAS-REQUIRED-CT-MEMBER-P`
- **Args**: `(STRUCT-NAME)`

  > T if STRUCT-NAME's struct/record definition has a :c-t member with no default.


---
### DEFUN `%CT-QUALIFIED-ARG-FITS-BARE-PARAM-P`
- **Args**: `(ARG-TYPE PARAM-TYPE)`

  > T when ARG-TYPE is a c-t-qualified struct type (NAME :k v ...) and PARAM-TYPE resolves to  >    the bare NAME of a struct with unspecified c-t members.


---
### DEFUN `TYPES-ASSIGNABLE-P`
- **Args**: `(SOURCE-TYPE TARGET-TYPE)`

  > Checks if source-type can be assigned to target-type.  >    This is true if:  >    1. The types feature exact equivalence (types-equivalent-p)  >    2. The source type represents a derived type that is substitutable for the target (is-substitutable-for?)  >    3. ADV-018: the source is a c-t-qualified struct (NAME :k v ...) and the target is the bare,  >       polymorphic NAME (see %ct-qualified-arg-fits-bare-param-p)


---
### DEFUN `HAS-ANCESTOR-PATH?`
- **Args**: `(FROM-TYPE TO-TYPE VISITED)`

  > Walk UP through ancestors from FROM-TYPE to find TO-TYPE.  >    Returns T if path exists, NIL otherwise.  >    VISITED hash table prevents infinite loops (from :equal cycles).


---
### DEFUN `GET-TYPE-BASE`
- **Args**: `(TYPE-NAME)`

  > Returns the base 'real' type for a given type (derived or real).  >    If the type is not in the derivation graph, returns the type itself.


---
### DEFUN `GET-REACHABLE-TYPES`
- **Args**: `(TYPE-NAME)`

  > Returns a list of all types that TYPE-NAME can substitute for (including itself).  >    Uses BFS to walk up the ancestor graph, plus handles :equal relationships.  >    Returns types in order from closest to farthest (BFS order).


---
### DEFUN `FIND-COMMON-PROMOTED-TYPE`
- **Args**: `(TYPE-A TYPE-B)`

  > Finds the best common type for promotion in binary operations.  >    Returns the closest common type that both can substitute for.  >   >    Algorithm:  >    1. Calculate all types type-a can reach (substitute for)  >    2. Calculate all types type-b can reach  >    3. Find intersection  >    4. Return the first common type in type-a's reachable list (closest to type-a)  >   >    Returns NIL if no common type exists.


---
### DEFUN `RESOLVE-DOMINANCE`
- **Args**: `(TYPE-A TYPE-B)`

  > Determines which type dominates in arithmetic operations.  >    Returns the dominant type, or NIL if the types cannot mix.  >   >    Brand-instance rules are applied BEFORE substitutability so that a brand  >    instance always wins over the plain type it descends from:  >    - Same type: return it.  >    - Both instances of the SAME brand (different vars): cannot mix -> NIL.  >    - One brand instance, one non-brand: brand instance dominates.  >    - Neither is a brand instance: standard substitutability /  >      find-common-promoted-type.


---
### DEFUN `COMPUTE-BASE-TYPE`
- **Args**: `(ORIGINAL-TYPE-NAME)`

  > Walks the original-type chain to find the root 'real' type.  >    Returns the base type name, or NIL if not found.


---
### DEFUN `%VALIDATE-DERIVED-TYPE-REGISTRATION`
- **Args**: `(NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)`

  > Checks if new-type-name is already registered identically (returns :already-registered),  >    otherwise performs collisions & presence checks, raising an error if anything is invalid.


---
### DEFUN `%UPDATE-DERIVED-TYPE-RELATIONSHIPS`
- **Args**: `(NEW-NODE NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)`

  > Updates ancestor/descendant relationships in *type-derivation-graph* based on subst-mode.


---
### DEFUN `%REGISTER-DERIVED-IN-CRISP-TYPES`
- **Args**: `(NEW-TYPE-NAME BASE-TYPE)`

  > Registers the derived type in *crisp-types* so type checking and casting work.  >    Derived types have identical memory layout to their base type.


---
### DEFUN `REGISTER-DERIVED-TYPE`
- **Args**: `(NEW-TYPE-NAME ORIGINAL-TYPE-NAME SUBST-MODE)`

  > Registers a new derived type in the type derivation graph.  >   >    Parameters:  >    - new-type-name: Symbol for the new derived type  >    - original-type-name: Symbol for the type being derived from  >    - subst-mode: One of :no, :equal, :descendant, :ancestor  >   >    Validates:  >    - Original type must exist (in *type-derivation-graph*, *crisp-types*, or *crisp-structs*)  >    - Subst-mode must be valid  >   >    Updates:  >    - Creates new type-node with computed base-type  >    - Updates ancestor/descendant relationships based on subst-mode


---
### DEFUN `REGISTER-SET-DERIVED`
- **Args**: `(ANCESTOR-TYPE-NAME DESCENDANT-TYPE-NAME)`

  > Registers a set-derived relationship between two existing struct types.  >    The descendant can implicitly substitute for the ancestor (like :descendant subst-mode).  >   >    Parameters:  >    - ancestor-type-name: The 'smaller' or contained type  >    - descendant-type-name: The 'larger' or extension type  >   >    Validates:  >    - Both types must exist  >    - Both must be structs (or derived from structs) -- not records, scalars, functions, or enums  >    - Ancestor size <= Descendant size  >    - Shape compatibility (flattened data members with matching types and byte offsets)  >    - No cycles in the type hierarchy DAG


---
### DEFUN `FLATTEN-STRUCT-DATA-MEMBERS`
- **Args**: `(STRUCT-DEF)`

  > Recursively flattens a struct definition to its scalar data members.  >    Returns a list of (type byte-offset) pairs, skipping padding fields.  >    Nested structs are expanded recursively.


---
### DEFUN `VALIDATE-SET-DERIVED-SHAPE`
- **Args**: `(ANCESTOR-STRUCT DESCENDANT-STRUCT ANCESTOR-NAME DESCENDANT-NAME)`

  > Validates shape compatibility for set-derived.  >    Flattens both structs and checks that each ancestor data member has a  >    matching data member in the descendant with the same type and byte offset.


---
### DEFUN `%ACCUM-KEY`
- **Args**: `(A B)`

  > The *accum-registry* key for the operand pair A, B, after alias resolution.


---
### DEFUN `%ACCUM-NUMERIC-PARTS`
- **Args**: `(TYPE-NAME)`

  > (values CATEGORY BITS) of TYPE-NAME's underlying primitive, or NIL if it is not numeric.


---
### DEFUN `%VALIDATE-ACCUM-PAIR`
- **Args**: `(A B ACCUM)`

  > Signals unless ACCUM can hold every product of A and B exactly.


---
### DEFUN `REGISTER-ACCUM-TYPE`
- **Args**: `(OPERANDS ACCUM)`

  > Records ACCUM as the accumulator of OPERANDS, a type name or a list of two.  (set-accum B A) also  >    makes A its own accumulator and B its base; (set-accum (B C) A) is a mixed-operand product.


---
### DEFUN `ACCUM-TYPE-OF`
- **Args**: `(A &OPTIONAL (B A))`

  > (accum A B).  A declared accumulator, else A itself when A and B are the same type: for the basic  >    types (accum T) is T.  NIL for an undeclared pair of different types.


---
### DEFUN `BASE-TYPE-OF`
- **Args**: `(TYPE-NAME)`

  > (base T): the base of a declared accumulator, else T.


---
### DEFUN `%TYPE-ACCESSOR-FORM-P`
- **Args**: `(SPEC)`

  > T for the type forms (accum T), (accum A B), (base T) and (scale T).


---
### DEFUN `RESOLVE-TYPE-ACCESSOR`
- **Args**: `(SPEC)`

  > The type named by the accessor form SPEC.  The one registry a future def-type-function would fill.  >    Endeavour 206: a microfloat block answers (accum T), (base T) and (scale T) from its own definition.  >    Only a block has a scale.


---
### DEFUN `QINT-ROLE`
- **Args**: `(TYPE-NAME)`

  > :base or :accum for a type made by def-qint or def-qint-product, else NIL.


---
### DEFUN `%QINT-SET-ROLE`
- **Args**: `(TYPE-NAME ROLE)`

  > Records TYPE-NAME's role.


---
### DEFUN `%QINT-CHECK-INTEGER`
- **Args**: `(TYPE-NAME)`

  > Refuses a quantized type built on anything but an integer.


---
### DEFUN `%REGISTER-TO-QINT`
- **Args**: `(NAME)`

  > Points (to-NAME ..) at analyze-to-qint in both packages.  This replaces the cast def-derived-type  >    registered, and *expression-analyzers* is rebuilt per compile, so it cannot outlive the type.


---
### DEFUN `REGISTER-QINT`
- **Args**: `(NAME ACCUM)`

  > Records NAME and ACCUM as the base and accumulator of a def-qint.


---
### DEFUN `REGISTER-QINT-PRODUCT`
- **Args**: `(NAME OPERANDS)`

  > Records NAME as the accumulator of a declared product of the def-qint types OPERANDS.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\types\registry.lisp`

### DEFUN `%ARCH-SUPPORTS-CLUSTERS-P`
- **Args**: `(ARCH)`

  > T if ARCH can form workgroup clusters.  NVIDIA Hopper (sm_90) or later only;  >    no Intel architecture has an equivalent.


---
### DEFVAR `*GENERIC-FUNCTIONS*`

  > Registry of generic function templates (functions with &optional or &key parameters)   >    that are instantiated lazily. Key: function name symbol. Value: generic-function-def struct.


---
### DEFVAR `*FUNCTION-TABLE*`

  > A hash table mapping function names (symbols) to a list of  >   FUNCTION-SIGNATURE structs. This supports overloading.


---
### DEFVAR `*DIFFERENTIABLE-FUNCTIONS*`

  > Registry of user def-functions for which a _GRAD backward companion has been generated.  > Maps function-name -> (:bkwd-name sym :n-float-params N :n-return M).


---
### DEFVAR `*FOREIGN-FUNCTIONS*`

  > Endeavor 122 (FFI). Registry of functions declared via def-foreign-function.  > Maps the function-name symbol -> the verbatim C name string to emit (no Crisp  > mangling). Presence here also tells codegen to give the external declaration the  > target-appropriate calling convention so it matches the linked .bc definition.


---
### DEFVAR `*CALL-GRAPH*`

  > A hash table representing the call graph of functions.  >   Keys are caller function names, values are lists of callee names.


---
### DEFVAR `*TEMPLATE-INSTANTIATOR-FN*`

  > Hook for template instantiation.  >    Called as (funcall *template-instantiator-fn* name arg-types callback).  >    The callback is (funcall callback form location).


---
### DEFVAR `*TEMPLATE-REGISTRY*`

  > Maps template names (symbols) to a LIST of template-data structs.  > This supports overloading templates by arity or other factors.


---
### DEFVAR `*INSTANTIATED-TEMPLATES*`

  > Tracks which specializations have already been generated.


---
### DEFVAR `*SIDE-CHANNEL-ORIGINATORS*`

  > A list of function names that trigger the implicit side-channel argument passing mechanism.


---
### DEFVAR `*ORIGINATOR-FUNCTIONS*`

  > A hash table containing the names of all functions that directly use a side-channel originator.


---
### DEFVAR `*IMPLICIT-ARG-MAP*`

  > A hash table mapping function names to the implicit side-channel arguments they require.


---
### DEFVAR `*RUNTIME-CHECKS-ENABLED*`

  > If true, runtime assertions (r-t-assert) are compiled.


---
### DEFVAR `*BRAND-DEFINITIONS*`

  > Maps (brand-name . struct-type) to brand-definition records.  >    Populated when def-struct / def-record with brand declarations are processed.


---
### DEFVAR `*DIFFERENTIATE-P*`

  > If T, enable differentiation mode. Activates branded type enforcement  >    for brands declared with :enforce :diff (the default).


---
### DEFVAR `*COMPILED-KERNELS*`

  > List of kernel names (symbols) compiled in the current session.


---
### DEFVAR `*EMIT-METADATA*`

  > If T, the compiler will generate a .metacrisp sidecar file for each orchestration/kernel.


---
### DEFVAR `*TARGET-BACKEND*`

  > The active target backend for compilation.  >    Supported values: :generic, :cpu, :spirv, :ptx.


---
### DEFVAR `*IR-TARGET-ARCH*`

  > The raw --ir-target-arch value as a keyword (e.g. :sm_90, :dg2), or NIL if unset.  >    Use (resolved-target-arch) for the effective arch (applies per-backend defaults).


---
### DEFUN `RESOLVED-TARGET-ARCH`

  > The effective target architecture keyword.  When --ir-target-arch is unset it defaults  >    per backend (Endeavor 137): sm_80 for :ptx, dg2 for :spirv, NIL otherwise.


---
### DEFUN `%ARCH-NAME-STRING`
- **Args**: `(ARCH)`

---
### DEFUN `%ARCH-HAS-PREFIX-P`
- **Args**: `(ARCH PREFIX)`

---
### DEFUN `%ARCH-VENDOR`
- **Args**: `(ARCH)`

  > Vendor of an arch keyword: :nvidia for sm_*, :intel for gen12/dg2/pvc/xe2, else NIL.


---
### DEFUN `%ARCH-SM-NUMBER`
- **Args**: `(ARCH)`

  > Numeric SM level for an sm_NN[a|f] arch (:sm_90 / :sm_90a -> 90), or NIL for non-NVIDIA.  >    Tolerates the architecture-specific `a`/`f` suffix (junk-allowed strips it).


---
### DEFUN `%ARCH-SUPPORTS-BLOCK-P`
- **Args**: `(ARCH)`

  > T if ARCH can realize :mode :block: NVIDIA TMA needs sm_90+; Intel LSC 2D block loads  >    need DG2 or newer (i.e. any Intel arch except Gen12).


---
### DEFUN `PTX-COMPUTE-CAPABILITY-STRING`

  > The llc -mcpu string for the PTX backend, from --ir-target-arch (default sm_80).  >    Endeavor 137: a bare sm_90 request is upgraded to sm_90a — Hopper's architecture-specific  >    features (TMA cp.async.bulk.tensor, wgmma) are gated behind the `a` target variant, and a  >    plain `.target sm_90` PTX JIT-rejects them at cuModuleLoad.  An explicit sm_90a/sm_90f (or  >    any other sm_*) passes through unchanged.


---
### DEFVAR `*CRISP-TYPES*`

  > A hash table mapping type names (symbols) to CRISP-TYPE structs.


---
### DEFVAR `*CRISP-STRUCTS*`

  > A hash table mapping struct names to CRISP-STRUCT-DEFINITION structs.


---
### DEFVAR `*CRISP-TYPE-ALIASES*`

  > A hash table mapping alias symbols to their target type specifiers.


---
### DEFVAR `*CRISP-TEMPLATE-ALIASES*`

  > A hash table mapping template alias names to (params . body-type-spec).


---
### DEFVAR `*DEFER-STRUCT-VALIDATION*`

  > If T, register-struct-definition will not error on unknown types but instead queue the definition.


---
### DEFVAR `*PENDING-STRUCT-DEFINITIONS*`

  > A list of (name members category) tuples that are waiting for types to be defined.


---
### DEFVAR `*CRISP-ENUMS*`

---
### DEFVAR `*EXPRESSION-ANALYZERS*`

  > A dispatch table mapping operator symbols to their analyzer functions.


---
### DEFMACRO `DEF-EXPRESSION-ANALYZER`
- **Args**: `(OPERATOR HANDLER-FN)`

  > A helper macro to register an operator's analyzer function.


---
### DEFVAR `*INERT-FUNCTIONS*`

  > Set of user functions intentionally skipped from _GRAD generation because  >    they have no differentiable parameters (their gradient is identically  >    zero). Calls to these are gradient-inert and are silently skipped during  >    the AD backward walk -- in contrast to genuinely non-differentiable  >    functions, whose _GRAD generation errored and which must still error if  >    called from a differentiable kernel. Cleared per-module in  >    analyze-signatures-pass.


---
### DEFVAR `*FN-NORMALIZED-INFO*`

  > Per-module map: function name -> plist (:params :body :entry-point-p),  >    captured during analyze-signatures-pass from the macro-expanded  >    def-function forms. Consumed by infer-param-uniformity. Cleared per-module.


---
### DEFVAR `*INFERRED-PARAM-UNIFORMITY*`

  > Per-module map: function name -> alist (param-name . :uniform|:divergent|  >    :unknown), the result of infer-param-uniformity. Applied (upgrade-only) to  >    the body-compilation environment by inject-implicit-arguments. Cleared  >    per-module.


---
### DEFVAR `*UNI-MEET-TABLE*`

  > Dynamic: hash callee-name -> (hash param-name -> accumulated meet state).  >    Bound for the duration of infer-param-uniformity.


---
### DEFUN `INITIALIZE-CRISP-TYPES`

  > Populates *crisp-types* with built-in scalar types and device vector types.


---
### DEFUN `%BOOL-TYPE-P`
- **Args**: `(TYPE)`

  > Endeavour 219: T when TYPE (after alias resolution) is the scalar type BOOL.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\types\validation.lisp`

### DEFUN `EXCLUDED-TEMPLATE-BASE-TYPE-P`
- **Args**: `(BASE-TYPE)`

  > Returns true if the base-type should be excluded from struct template processing.  >    Excludes COMMON-LISP special forms like FUNCTION and QUOTE to prevent package lock violations.


---
### DEFUN `RESOLVE-TYPE-ALIAS`
- **Args**: `(TYPE-SPEC)`

  > Fully resolves a type alias chain, returning the underlying type.  >    Includes cycle detection to prevent infinite loops.  >    SIGNALS ERROR if a cycle is detected.


---
### DEFUN `%BARE-STORAGE-HANDLE-VALUE-ERROR`
- **Args**: `(ITEM SPEC)`

  > Raises an intelligent error when a bare address-space/access/align value  >    is found in a storage handle type spec, suggesting the correct key-value form.


---
### DEFPARAMETER `+CACHE-INTENTS+`

  > Endeavour 192: the intents a storage-handle type may declare with :cache.


---
### DEFUN `%CACHE-INTENT-KEYWORD`
- **Args**: `(X)`

  > Endeavour 192.  X as one of +CACHE-INTENTS+ (compared by name, so the reader package does not  >    matter), or NIL.


---
### DEFUN `%PARSE-CACHE-HINT`
- **Args**: `(VALUE SPEC)`

  > Endeavour 192.  Validate the value of a :cache option in SPEC and return the normalized hint  >    (INTENT PREFETCH): INTENT one of +CACHE-INTENTS+, PREFETCH 64 / 128 / 256 or NIL.  >    Accepts a bare intent (:streaming) or a list (:streaming :prefetch 256).  Refuses anything  >    else with a message naming the legal values.


---
### DEFUN `%CHECK-CACHE-HINT-ADDRESS-SPACE`
- **Args**: `(HINT ADDR SPEC)`

  > Endeavour 192.  Refuse a :cache HINT on a storage handle whose address space ADDR is not  >    :global.  :local (shared memory) gets its own message: L1/L2 hints mean nothing there, and a  >    silently dropped hint would be worse than a refusal.  ADDR NIL (incomplete type) is let through.


---
### DEFUN `%CACHE-HINT-OF-TYPE`
- **Args**: `(TYPE-SPEC)`

  > Endeavour 192.  The normalized (INTENT PREFETCH) :cache hint carried by a DECLARED type, or NIL.  >    TYPE-SPEC is what a kernel signature declares: an alias symbol, followed through  >    *CRISP-TYPE-ALIASES* (whose values are the RAW specs, :cache included), or a raw storage-handle  >    list.  (:default NIL) -- no intent, no prefetch -- normalizes to NIL, i.e. exactly 'no key'.


---
### DEFUN `%EXPAND-VECTOR-TYPE-SPECIFIER`
- **Args**: `(ELEMENT-TYPE REST-ARGS SPEC)`

---
### DEFUN `%EXPAND-MATRIX-TYPE-SPECIFIER`
- **Args**: `(ELEMENT-TYPE REST-ARGS SPEC)`

---
### DEFUN `%EXPAND-TENSOR-TYPE-SPECIFIER`
- **Args**: `(BASE ELEMENT-TYPE REST-ARGS SPEC)`

---
### DEFUN `%EXPAND-CELL-TYPE-SPECIFIER`
- **Args**: `(BASE ELEMENT-TYPE REST-ARGS SPEC)`

---
### DEFPARAMETER `*SOA-VECTOR-PROPERTY-NAMES*`

  > Endeavour 222 (D7): the soa-vector property names (each read as NAME~).  A struct member with  >    one of these names would make (NAME~ sv) ambiguous, so such a struct is not a soa-vector element.


---
### DEFUN `EXPAND-STORAGE-HANDLE-TYPE-SPECIFIER`
- **Args**: `(SPEC)`

  > Expands storage handle type specs into canonical positional forms.  >    Cell   → (cell  elem addr)              [3-tuple].  >    Vector → (tensor elem 1 addr align ct)  [6-tuple, sugar for tensor N=1].  >    Matrix → (tensor elem 2 addr align ct)  [6-tuple, sugar for tensor N=2].  >    Tensor → (tensor elem N addr align ct)  [6-tuple].  >    Soa-vector → (soa-vector S addr align)  [4-tuple, endeavour 222].  >    ct defaults to :last; :row-major/:col-major are matrix-only aliases for :last/:first.


---
### DEFUN `PARSE-TEMPLATE-PARAMETER-SPEC`
- **Args**: `(PARAM)`

  > Parses (Name [Type] [Default]) -> (list Name Type Default)


---
### DEFUN `VALIDATE-TEMPLATE-ARG`
- **Args**: `(ARG TYPE NAME)`

---
### DEFUN `CANONICALIZE-TYPE-SPECIFIER-BASE`
- **Args**: `(SPEC)`

  > Canonicalizes type specifiers.  >    Extended: (array T N) is returned as-is before the template path, preventing  >    mangle to ARRAY_LONG_5 via the get-template-arity=2 path.  >   >    Endeavour 206: canonicalize-type-specifier (below) resolves a handle's accessor element type.


---
### DEFUN `CANONICALIZE-TYPE-SPECIFIER`
- **Args**: `(SPEC)`

  > Endeavour 206: a handle's element type may be an accessor, as in (vector (accum T) ...).


---
### DEFUN `%TYPE-ATOM-EQUAL-P`
- **Args**: `(A B)`

  > Package-agnostic atom comparison for type specs.  >    Symbols compared by name (string-equal); others compared by equal.


---
### DEFUN `%TYPE-SPEC-EQUAL-P`
- **Args**: `(T1 T2)`

  > Recursive package-agnostic comparison of type spec trees.  >    Used in types-equivalent-p for the cons-vs-cons case.


---
### DEFUN `TYPES-EQUIVALENT-P`
- **Args**: `(T1 T2)`

  > Checks if two types are equivalent, with alias resolution and template handling.  >    FIX: Always canonicalize list type specs (not just CELL) to strip keyword labels  >    before mangling comparison. This supports def-type aliases for any template type.  >    FIX2: Use %type-spec-equal-p (package-agnostic) for cons-vs-cons case.  >    FIX3: Use compiler-session check instead of broken (boundp '*current-module*).


---
### DEFUN `GET-TEMPLATE-ARITY`
- **Args**: `(NAME)`

  > Returns the arity (number of type parameters) for a registered template, or nil.


---
### DEFUN `VALID-BASIC-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Checks if type-spec is a valid basic symbol type (built-in, struct, or function reference).


---
### DEFUN `VALID-FUNCTION-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Checks if type-spec is a valid function literal or descriptor.  > Extended to also accept raw (function ...) forms from the Crisp reader  > (i.e., #'(float float => float) which the CL reader gives as (function ...)).


---
### DEFUN `%INSTANTIATE-TEMPLATE-IF-NEEDED`
- **Args**: `(BASE-TYPE TEMPLATE-ARGS MANGLED-NAME)`

  > Helper: Attempts to instantiate a template if not already instantiated.  >    Returns T if template exists/instantiated successfully, NIL otherwise.  >    FIX3: Use (and *compiler-session* (compiler-session-module *compiler-session*))  >    instead of (boundp '*current-module*) — the latter always returns NIL because  >    *current-module* is a define-symbol-macro, not a defvar special variable.  >    Endeavour 224: a constructor _WRAPPER with no compile-time fields is compiled like any function.


---
### DEFUN `%VALIDATE-TEMPLATE-INSTANTIATION`
- **Args**: `(BASE-TYPE TEMPLATE-ARGS)`

  > Helper: Validates a template instantiation, checking if it's already defined  >    or can be instantiated. Returns T if valid, NIL otherwise.


---
### DEFUN `VALID-PARAMETERIZED-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Checks if type-spec is a valid parameterized type (cell, templates, array, etc).  >    Extended to recognise (array T N), reject nested arrays, and accept symbol counts  >    (e.g. the symbol |5| produced by unmangle-template-struct-name).


---
### DEFUN `VALID-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Checks if a type specifier is valid.  >    Handles simple types, parameterized types, and function literals/types.  >    Endeavor 122 Pass 4: accepts (c-handle ...).


---
### DEFUN `TYPE-EQUAL-P`
- **Args**: `(T1 T2)`

---
### DEFUN `ENCODE-ADDRESS-SPACE`
- **Args**: `(AS)`

  > Maps a keyword address space to an integer, sensitive to *target-backend*.


---
### DEFPARAMETER `*RESOLVE-DEPTH*`

---
### DEFUN `FIND-TEMPLATE-ROBUST`
- **Args**: `(NAME)`

---
### DEFUN `%ARRAY-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Returns T if TYPE-SPEC is a list form whose head is the symbol ARRAY.  >    Used throughout the array implementation to identify (array T N) type specs.


---
### DEFUN `%DERIVED-TYPE-ACTUAL-SYMBOL`
- **Args**: `(TYPE-SPEC)`

  > When symbol TYPE-SPEC names a DERIVED type (a node with an original type in *type-derivation-graph*),  >    the symbol its node is filed under -- TYPE-SPEC itself, or its namesake in :crisp-language -- else  >    NIL.  The :crisp-language lookup INTERNs, exactly as resolve-type-to-llvm always did.


---
### DEFUN `%TEMPLATE-STRUCT-TYPE-SPEC-P`
- **Args**: `(TYPE-SPEC)`

  > True when TYPE-SPEC is a parameterized struct -- a valid (TEMPLATE ARGS...) form of a known template,  >    or a symbol that unmangles to one.


---
### DEFUN `%RESOLVE-TEMPLATE-STRUCT-NAME`
- **Args**: `(TYPE-SPEC)`

  > The mangled struct name of parameterized struct TYPE-SPEC, instantiating the template on demand --  >    evaluated, and compiled into the current module when one is open.


---
### DEFUN `RESOLVE-TYPE-TO-LLVM`
- **Args**: `(TYPE-SPEC)`

  > Resolves a Crisp type specifier to an LLVM type reference.  >    Extended to handle (array T N) → LLVM [N x T_llvm].  >    Extended to normalize VECTOR/MATRIX sugar to TENSOR before dispatch,  >    and to canonicalize type alias values before recursing.


---
### DEFUN `INCOMPLETE-TYPE-P`
- **Args**: `(TYPE-SPEC)`

  > Checks if a type specifier is incomplete (missing required compile-time properties).  >    Returns T if incomplete, NIL if complete.


---
### DEFUN `EXTRACT-POSITIONAL-FROM-KEYWORD-ARGS`
- **Args**: `(ARGS NUM-PARAMS)`

  > Extract NUM-PARAMS positional template args from ARGS when (length ARGS) > NUM-PARAMS.  >   >    Two conventions are supported:  >    1. Labeled style: (:label value) pairs identify template params by a descriptive name.  >       e.g. (int :address-space :global :access :read-write) with arity 3  >            => (int :global :read-write)  >    2. Positional+c-t style: first NUM-PARAMS args are positional template args;  >       any remaining args are compile-time field overrides handled elsewhere.  >       e.g. (int :blue :stitching-c :black) with arity 2  >            => (int :blue)  >   >    Disambiguation: label-strip the entire list.  If the result has exactly  >    NUM-PARAMS elements, the labeled convention was used and that result is  >    returned.  Otherwise the positional+c-t convention was used and the first  >    NUM-PARAMS elements of ARGS are returned unchanged.


---
### DEFUN `%SOA-TYPE-ENTRY`
- **Args**: `(TYPE)`

  > Endeavour 222: the *crisp-types* entry for the symbol TYPE (either package), or NIL.


---
### DEFUN `%SOA-CLASSIFY-MEMBER`
- **Args**: `(TYPE)`

  > Endeavour 222 (D6): classifies the type of a soa-vector member.  >    :ok    -- a scalar number type (or a type derived from one) or a small vector (float4 etc.)  >    :brand -- a brand declared in the struct (deferred until after 1.0)  >    :bool  -- bool (containers of bool are deferred, 219)  >    :bad   -- anything else: a struct, record, array, storage handle, enum, pointer ...


---
### DEFUN `%SOA-RUNTIME-MEMBERS`
- **Args**: `(STRUCT-DEF)`

  > Endeavour 222: the runtime members (name type ...) of STRUCT-DEF, in declaration order;  >    compile-time (:c-t) members take no storage and are skipped.


---
### DEFUN `%EXPAND-SOA-VECTOR-TYPE-SPECIFIER`
- **Args**: `(ELEMENT-TYPE REST-ARGS SPEC)`

  > Endeavour 222: expands (soa-vector S &key address-space align) to the canonical positional  >    (soa-vector S addr align) -- the template order of the builtin soa-vector def-record.  >    Like vector, :address-space and :align have no default (NIL = incomplete).  The canonical  >    form re-expands to itself: bare address-space and align values are accepted, as for cell.  >    :direction (220's in-/out- aliases) is accepted and dropped.  No :length, no :cache.


---
### DEFUN `%CHECK-SOA-VECTOR-ELEMENT`
- **Args**: `(ELEMENT-TYPE SPEC)`

  > Endeavour 222 (D6): signals crisp-compiler-error unless ELEMENT-TYPE is a def-struct whose  >    members are all scalars or small vectors.  An element we cannot resolve yet (a template  >    parameter, a templated struct, a struct registered later) is let through: it is checked  >    again when the type is used.  >    Endeavour 225 (BUG 206): a template-struct element is instantiated first, so it resolves.


---
### DEFUN `%CHECK-SOA-VECTOR-MEMBERS`
- **Args**: `(STRUCT-NAME SPEC)`

  > Endeavour 222 (D6, D7): signals crisp-compiler-error unless every runtime member of STRUCT-NAME  >    is a scalar or a small vector (D6) and none is named like a soa-vector property (D7).  >    SPEC is the soa-vector type spec, for the log.


---
### DEFUN `%225-ENSURE-TEMPLATE-STRUCT-INSTANTIATED`
- **Args**: `(TYPE)`

  > Endeavour 225 (BUG 206): when TYPE is a template struct instance such as (complex float) whose  >    struct is not defined yet -- no parameter or earlier form of the kernel made one -- instantiate  >    it now through %resolve-template-struct-name (as a parameter's type is).  A kernel whose first  >    complex value is a scratch tile, which every fft! kernel can be, otherwise fails: (real~ tile i)  >    is not recognized as a member access.  Anything else, or an instance that exists, is left alone.


---
## File: `C:\Users\cperk\Documents\crisp-man\src\utils.lisp`

### DEFMACRO `LET-D`
- **Args**: `(BINDINGS &BODY BODY)`

  > A debugging version of `let*`.  >   >   It behaves exactly like `let*`, but inserts a `(log:debug ...)` statement  >   after each variable is bound to log its name and value.  >   >   Example:  >     (let-d ((a 10)  >             (b (* a 2)))  >       b)  >   Will log:  >     DEBUG: let-d: A => 10  >     DEBUG: let-d: B => 20


---
### DEFUN `ADVISE-FUNCTION`
- **Args**: `(FN-SYMBOL)`

  > Replaces a function's definition with a logging wrapper.  >   The wrapper logs arguments on entry and return values on exit.  >   It correctly handles multiple return values.


---
### DEFUN `INITIALIZE-ADVISEMENTS`

  > Advises a hard-coded list of functions for debugging purposes.


---
### DEFUN `DUMP-ENV`
- **Args**: `(ENV &KEY (TITLE Environment Dump))`

  > Prints the contents of a semantic environment to *debug-io* in a formatted way.  >   The environment is expected to be an alist of (name type) pairs.


---

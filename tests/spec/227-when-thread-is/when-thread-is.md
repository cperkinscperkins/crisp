# Endeavour 227 -- the when-thread-is family, and BUG 173

Opened 2026-12-23, branch `When-thread-is`.  First of the 1.0 medium items (the order agreed: this,
then `def-parameter`, then DLPack, then sorting).

From the 1.0 list:

> when-thread-is variants .. need to standardize putting x y z ID in a list or not.  Decide, update
> implementation (maybe) and doc.  Plus implement outstanding ones (not many).

Plus BUG 173, the 3-D launch bug, which is where `when-thread-is-3d` (193/52) failed on the H100.

## Scope (proposed)

1. **Fix BUG 173** in both host-code generators: a 3-D `local-size` / `global-size` must reach the
   launch intact.  BUG 174 (a quoted `:set-to '(16 8)` crashes both hoisters) sits in the same code
   and could ride along.
2. **Decide the spelling** of multi-dimensional ids (flat or in a list) for the whole family, and
   apply it.
3. **Implement the outstanding forms** in that spelling.
4. **Docs:** ideal_001 status marks, the "when-thread-is" section, writing-crisp.

## Outcome (2026-12-24) -- DONE, pending Chris's review

Chris agreed the spelling (C) and the smaller questions on 12-23, dropped the global offset, and asked me
to finish the endeavour unattended.  Built:

- **Spelling C for the whole family.**  An atom or one-element list is ONE id (the linear id); a list of
  2-3 is per-dimension; ids are any expression.  Refused, with messages that name the right spelling: a
  bare call `(- n 1)` in id position, the flat `(when-thread-is 3 2 ...)`, 0 or >3 ids, a lane list.
- **`when-group-is`** (one id = linear group id; list = `get-workgroup-id d`).  A plain `when`, so the
  uniformity analysis allows a barrier inside when the ids are uniform (spec 04).
- **Multi-dim `when-thread-in-group-is`**, via the linear local id (BUG 079), with range checks.
- **`when-is-last-workgroup`**, a macro: two implicit scratch cells in a `let` (Pass 1 expands macros, so
  they become implicit args like hand-written scratch; each site gets its own), every-thread release
  fence + barrier, thread 0's fence + ticket, barrier, `when+` on the flag, acquire fence, counter reset.
  The ticket is `%last-workgroup-ticket-form`, now shared with grid-reduce!'s three last-man lowerings.
- **`when-thread-is`** no longer subtracts the global offset; no `abs-when-thread-is`.
- **BUG 173** (hoisters, src direct) and **BUG 174** (overlay) fixed; bugs.md updated.
- **Docs:** ideal_001 (family sections rewritten, all ✅; index line for abs-when-thread-is removed;
  atomics example `(0)` -> `0`; anchors), chapters regenerated, future-directions.md
  (abs-when-thread-is + the offset disagreement), writing-crisp.md §6 (elections bullet),
  reference.md / call graph / globals / specials regenerated.
- **Migrated:** 193/51 and 193/52 respelled as lists; 193/errors/04 (literal ids only) deleted.

### Where the code is (FOLDED 2026-12-24)

The overlay was folded by script (`put_temp_files_here/227-fold/`: inventory.py, fold.py, empty_overlay.py;
LIVE copies by offset, never retyped) and emptied in the same step, since it held a capture wrapper.

- `src/macros.lisp` -- the family's macros (edited directly during the endeavour: macros can't live in
  the overlay): `when-thread-in-warp-is`, `when-thread-in-group-is`, `when-group-is` (new),
  `when-thread-is`, `when-is-last-workgroup` (new).  Folded in under the 227 header, before the first
  macro: `%227-fail`, `%227-names-a-call-p`, `%227-election-ids`, `%227-warp-lane-id`,
  `%227-local-coordinates-test`, `%227-linear-group-id-form`, `%227-check-last-workgroup-bindings`,
  `%227-last-workgroup-body` (the LAST copy of each; the three superseded first copies were dropped).
- `src/package.lisp` -- `when-group-is`, `when-is-last-workgroup` exported and imported, like the rest.
- `src/analysis/ops.lisp` -- `%last-workgroup-ticket-form` (new, before its first user);
  `%fused-grid-reduce-last-man-form`, `%fused-grid-reduce-dependent-form`, `%grid-reduce-last-man-expand`
  replaced in place (the ONLY change in each is the ticket call; the diff is 3 lines per function).
- `src/analysis/core.lisp` -- `%227-unquote-set-to` (new); the `internal-def-function` wrapper MERGED:
  `(setf declarations (mapcar #'%227-unquote-set-to declarations))` is now the function's first body
  form (and a BUG 174 docstring line).  `*227-original-internal-def-function*` is gone.
- `src/hoist-l0/main.lisp`, `src/hoist-cuda/main.lisp` -- BUG 173, direct (hoist overlay hook is broken).

**Fold verification (2026-12-24):** IR corpus 2674 jobs and hoist corpus 318 jobs byte-identical to the
last overlay build (one before-side "Access is denied" temp-file flake, 105/12 `--differentiate`; the
folded side compiled it).  The overlay build's three "Duplicate definition" warnings (the dead copies) are
gone.  gen-specials dropped only `*227-ORIGINAL-INTERNAL-DEF-FUNCTION*`; reference / call graph / globals
/ status csv regenerated.  Unit 398/398; negative 540/540 (the five 227 error specs are inside ci-stop
now); E2E 227 19/19, 193 29/29, 175 82/82; `--differentiate` 227 19/19, 193 29/29.

### Decisions I made while Chris slept (review these)

1. **A one-element list is one id**, `((- n 1))` and `(n)` alike -- the linear id, not "dimension 0".
   Otherwise the wrapped computed id would mean something different from the bare atom.
2. **"Names a function"** = `fboundp`, special operator, a Crisp analyzer/builtin, or a def-function.
   A per-dim list whose first element is a variable that shares a name with a CL function (`(max 5)`)
   is refused too; the message says why.
3. **`when-group-is` is a plain `when`**, not `when+`: `when+` demands a provably uniform condition and
   would refuse a variable id even with no barrier inside (spec 09).  With a plain `when`, a barrier is
   allowed exactly when the uniformity analysis can prove the ids uniform.
4. **when-is-last-workgroup's thread 0 also fences before its ticket** (on top of every thread's fence +
   barrier), so the release does not lean on the barrier's cumulativity; cf. F-209-4.  Costs one fence
   per workgroup.
5. **The reset happens at the start of the elected body**, not the end (every ticket is already drawn).
6. **grid-reduce! shares only the ticket** (`%last-workgroup-ticket-form`).  Its election differs in the
   release (thread 0's own partial, so no every-thread fence) and in counting `(get-num-groups 0)`.
   Sharing more would have changed grid-reduce!'s IR.
7. **Error messages print user forms in :crisp-language, lower case** (`%227-fail`), so
   `(- n 1)`, not `(- CRISP-LANGUAGE::N 1)`.
8. **The offset builtins still compile** (087/08 pins `get-global-id-abs`); only the docs dropped them.
9. **ci-stop left at 226.**  Moving it to 227 puts these specs in CI; your call when you fold.
   (Chris moved it on 2026-12-24; CI green.)

### Open / follow-ups

- ~~CUDA metal for 01/02 (and the 227 metal specs).~~  DONE 2026-12-24 on an H100, 24/24 (see Tests).
- grid-reduce! counts `(get-num-groups 0)` and indexes partials by `(get-workgroup-id 0)`: in a 2-D
  launch it is wrong (pre-existing; `when-is-last-workgroup` uses the total).  Logged as BUG 214:
  measured on the BMG, a 2x2-workgroup launch sums to 128 instead of 256.
- `--hoist-kernel=source`'s compile-API launch cross-check compares two block axes (`crisp_b[2]`); a z
  mismatch would go unflagged.
- No relaunch test of the counter reset (no `HOIST-RELAUNCH`; same gap as grid-reduce!).
- The 193 unit file under `--differentiate` (see Tests).

## Where things stand (as of 2026-12-23, before the implementation)

| form | spec | built | ids today |
|---|---|---|---|
| `when-thread-is` | ⚠️ | yes (193) | 1-3 **literal** ints, flat: `(when-thread-is 3 2 1 ...)`.  1 id = linear global id; 2-3 ids = each dim's global id less its offset |
| `abs-when-thread-is` | ⚠️ | **no** | -- |
| `when-thread-in-group-is` | 📝 | 1-id only (175) | 1 id, compared to the LINEAR local id (BUG 079: `(get-local-id 0)` misbehaves on SPIR-V) |
| `when-group-is` | 📝 | **no** | -- |
| `when-thread-in-warp-is` | ✅ | yes (175) | 1 lane |
| `when-is-last-workgroup` | 📝 | **no** (the internal `last-man` of `grid-reduce!` is its machinery) | spec writes `()`, `(id)`, `(x y z)`: a list, and a BINDING, not a comparison |

Usage across the repo (`.crisp`, `.lisp`, `.md`, `.py`), by first argument:

- `when-thread-in-group-is 0`: 52
- `when-thread-is 0`: 18
- `when-thread-in-warp-is 0`: 10
- Multi-id uses: only 193/51 (2-D) and 193/52 (3-D), plus the spec's own examples.

The spec already disagrees with itself: ideal_001:7678 (atomics) writes `(when-thread-in-group-is (0) ...)`,
a list, where everything else is flat.  And the spec writes the id as "someId", which reads as any
expression, while 193/errors/04 pins today's rule: ids must be literal integers, because a flat
form tells ids from body by `integerp`.

## The decision: flat or list

**A. Flat, as today.**  `(when-thread-is 0 ...)`, `(when-thread-is 3 2 1 ...)`.
- Reads best for the common case.
- Ids must stay literal integers: `(when-thread-is n ...)` cannot be told from a body form, and an
  expression id `(- n 1)` never can.
- Nothing to migrate.

**B. Always a list.**  `(when-thread-is (0) ...)`, `(when-thread-is (3 2 1) ...)`.
- No ambiguity: ids can be any expression, `(when-thread-is ((- n 1)) ...)` or `((- nx 1) 0)`.
- Matches Lisp convention for a leading "spec" list (`dotimes`, `with-slots`), and the spec's own
  `when-is-last-workgroup (x y z)`.
- Taxes the 80 uses of the 1-D form with parentheses they don't need.

**C. Both: an atom is a 1-D id, a list is per-dimension ids.**
- `(when-thread-is 0 ...)`, `(when-thread-is n ...)`, `(when-thread-is (3 2 1) ...)`,
  `(when-thread-is (x y) ...)`.
- The common case stays as it is.  Variables become legal ids (lifting the 193/errors/04 rule), and
  multi-dim becomes unambiguous.
- One sharp edge: a computed 1-D id must be wrapped, `((- n 1))`.  Written `(when-thread-is (- n 1) ...)`
  it would read as three per-dimension ids (`-`, `n`, `1`).  The macro can catch exactly that case
  (a list whose first element names an operator or function) and say "write ((- n 1))".
- Migration: 193/51, 193/52, 193/errors/04, and the spec examples.  No 1-D use changes.

**DECIDED (Chris, 2026-12-23): C**, and all four smaller questions as leaned below: one id = linear
id (also for `when-group-is`); build `abs-when-thread-is` with an IR claim; `when-group-is` is
workgroup-uniform (barrier OK); `when-is-last-workgroup` is in only if it is "free" (reuses
`grid-reduce!`'s last-man), otherwise its own endeavour.

**Recommendation: C.**  It keeps the 80 one-id uses untouched, fixes the "literal only" limitation,
and gives the multi-dim forms one unambiguous spelling shared by the whole family.  The flat
`(when-thread-is 3 2 1 ...)` would become an error naming the list form (pre-1.0: no deprecation
period).  `when-thread-in-warp-is` stays 1-id (lanes are 1-D).

### Smaller questions that come with it

1. **What one id means in a multi-dim launch.**  Today `when-thread-is` and `when-thread-in-group-is`
   compare the LINEAR id (the spec says dim 0).  I'd keep linear, document it, and make `when-group-is`
   with one id compare the linear group id too, for consistency.
2. **`abs-when-thread-is`: keep it?**  It differs from `when-thread-is` only when a global offset is
   set.
   - CUDA has no global offset at all.
   - Level Zero has one (`zeKernelSetGlobalOffsetExp`), but our host code never sets it.
   - So no metal test can tell the two apart; only an IR claim can (the relative form subtracts
     `get-global-offset`, the absolute form doesn't).
   - Options: build it with an IR-level test, or drop it from the spec as not worth its surface.
     I lean towards **build it**: it's a handful of lines, and the spec's motivation (concurrent
     launches with offsets) is real on Level Zero.
3. **`when-group-is` and barriers.**  It elects a whole workgroup, so `sync-workgroup` inside it is
   safe: every thread of that group arrives.  The divergence check must treat it as
   workgroup-uniform, unlike `when-thread-is` / `when-thread-in-group-is`.  Spec 04 claims this.
4. **`when-is-last-workgroup`: in or out?**  It is the "last workgroup standing" pattern, and its
   `(id)` is a binding, not a comparison.  The machinery exists (`grid-reduce!`'s last-man: global
   counter, fence, atomic decrement).  In scope if it can reuse that directly.  If it needs a second
   copy of the machinery, it becomes its own endeavour.  I'd look before deciding.

## Findings after the decision (2026-12-23)

### `when-is-last-workgroup`: nearly free, so IN

The election already exists, written inline in `%grid-reduce-last-man-expand` (src/analysis/ops.lisp):
thread 0 draws a ticket from a global counter, publishes the verdict through a local flag cell, a
barrier, then `when+` on the flag, and the elected group resets the counter.  The scratch is also
already there: grid-reduce's implicit `:atomic-counter` (global uint cell, zeroed by the host) and
`:election-flag-cell` (local uint cell).

Plan: extract the election into one helper that both `grid-reduce-last-man!` and a new analysed
`when-is-last-workgroup` call (reuse, not a second copy; grid-reduce's IR must not move, so the
corpus compare proves the refactor inert).  Four differences from grid-reduce:

1. **Release by every thread.**  grid-reduce's partial is written by thread 0 itself, so only
   thread 0 fences.  Here the data the body depends on was written by ALL threads, so every thread
   fences, then the barrier, then thread 0's ticket (the spec's implementation note has exactly
   this order).
2. **Total groups**, not `(get-num-groups 0)`: the ticket that elects is `total-groups - 1`.
3. **Bindings:** `()`, `(wg)` (linear group id), `(gx gy [gz])`.
4. **One counter per site**, with deterministic names (Pass 1 and Pass 2 must agree;
   `%implicit-scratch-binding-name` keys on the reduction variable, which this form lacks).

Not testable on metal: that the counter is back at zero for the NEXT launch (no
`HOIST-RELAUNCH` directive yet; 179 proposed it).  grid-reduce has the same gap.

AD: the body reads what other workgroups wrote, which is cross-workgroup dataflow and invisible to
AD.  The specs here have no differentiable value, except 22, whose skip names the gap.

### A latent offset inconsistency (pre-existing, found while writing spec 11)

Three places disagree about whether `get-global-id` includes the global offset:

- **ideal_001's builtin table:** `get-global-id` "always starts at 0", so it is relative.
- **The codegen** lowers it to SPIR-V `GlobalInvocationId`, which under OpenCL semantics INCLUDES
  the offset, so it is absolute.  Yet `get-global-id-abs` is synthesised as
  `GlobalInvocationId + GlobalOffset`, which adds the offset twice.
- **`when-thread-is`** (2-3 ids) compares `get-global-id - get-global-offset`.  That is right if
  `get-global-id` is absolute, and wrong if it is relative.

Whichever reading is meant, one of the three is wrong.  It is invisible today because nothing ever
sets an offset (CUDA has none, and our L0 host code never calls `zeKernelSetGlobalOffsetExp`).
`abs-when-thread-is` sits right on it.

The tidy resolution: `get-global-id` stays relative as the spec says
(`GlobalInvocationId - GlobalOffset` on SPIR-V, unchanged on PTX), `get-global-id-abs` becomes plain
`GlobalInvocationId`, and both elections use them.  Spec 11's IR claim holds either way (the
relative form reads `GlobalOffset`, the absolute form doesn't).  Making `get-global-id` relative
touches every SPIR-V kernel, so this is Chris's call, and maybe a BUG number rather than 227 scope.

**RESOLVED (Chris, 2026-12-23): drop the offset.**  It is SPIR-V only (CUDA has none), the offset
builtins had already moved to future-directions.md in the doc clean-up, and 1.0 doesn't need them.  So:
`when-thread-is` no longer subtracts `get-global-offset`; `abs-when-thread-is` joins the builtins in
future-directions.md (with the three-way disagreement above recorded there, for whoever revives it);
specs 10 and 11 and the unit IR claim are gone.  The builtins themselves still compile (087/08 pins
`get-global-id-abs`) but are undocumented.

### Two notes for the implementation

- **What one id means in a multi-dim launch.**  `get-global-linear-id` is WORKGROUP-major
  (`flat_wg * lws_total + flat_lid`), not row-major over the global ids.  They coincide in 1-D and
  for id 0.  In 2-D, (9,5) of 16x8 in 8x4 groups is linear 105, not 89.  The docs must say which.
- **BUG 079 vs. per-dimension local ids.**  A comparison against `(get-local-id d)` is unreliable
  on SPIR-V.  The multi-dim `when-thread-in-group-is` should compare `get-local-linear-id` against
  `x + lsx*(y + lsy*z)` instead, which is how the 1-id form already dodges 079.  Spec 08 is
  written to catch a direct per-dimension compare: its body reads no linear id.

## Tests

All on the BMG, 2026-12-24, after the implementation.  The "before" column is the TDD state of 12-23.

| spec | kind | before | after (BMG metal) |
|---|---|---|---|
| 01-bug173-launch-shape-3d-metal | regression: geometry the kernel sees | FAIL `122 422 444 3` | PASS `222 222 444 3` |
| 02-bug173-thread-count-3d-metal | regression: threads that run, counted | FAIL `64 1 18 3` | PASS `64 33 18 3` |
| 03-when-group-is-metal | one id | unsupported form | PASS `120 121 122 123` |
| 04-when-group-is-allows-sync-workgroup | barrier inside (spv + ptx) | unsupported form | PASS (compiles) |
| 05-when-thread-is-variable-id-metal | an atom id may be a variable | -- | PASS `103 1 2 3` |
| 06-when-thread-is-expression-id-metal | computed one-id `((+ ...))` | -- | PASS `121 1 2 3` |
| 07-when-thread-is-list-2d-metal | per-dim list, one element computed | -- | PASS `509 1 2 3` |
| 08-when-thread-in-group-is-list-2d-metal | per-dim LOCAL ids; BUG 079 watch | -- | PASS `31 131 231 331` |
| 09-when-group-is-list-2d-metal | per-dim group ids, one a variable | -- | PASS `100 101 102 103` |
| 20-when-is-last-workgroup-metal | one election, sees every group's writes | -- | PASS `16 16 3 3` |
| 21-when-is-last-workgroup-binding-2d-metal | `(gx gy)`; counts ALL groups | -- | PASS `16 7 16 3` |
| 22-when-is-last-workgroup-allows-sync-workgroup-metal | barrier in the body (spv + ptx) | -- | PASS `3 2 1 0` |
| 23-when-is-last-workgroup-twice-metal | two sites, two counters | -- | PASS `16 11 12 3` |
| errors/01-bare-computed-id | `(when-thread-is (- n 1ul) ...)` | -- | refused: "in a list of its own" |
| errors/02-two-bare-ints | the old flat `(when-thread-is 3 2 ...)` | -- | refused: "as one list" |
| errors/03-too-many | four ids | -- | refused: "takes 1 to 3 ids" |
| errors/04-warp-pair | `(when-thread-in-warp-is (1 0) ...)` | -- | refused: "a warp lane is a single id" |
| errors/05-bare-name | `(when-is-last-workgroup wg ...)` | -- | refused: "its bindings in a list" |

(10 and 11, `abs-when-thread-is`, were dropped with the offset; see above.)

- **Positive controls, before the implementation** (12-23): each TDD spec, with its form replaced by a
  plain `when` / `let` on the builtins, compiled, and the seven deterministic ones printed the expected
  buffers on the BMG (`put_temp_files_here/227/zz-ctl/`).
- **Positive controls of the error specs** (12-24): each kernel the message says to write compiles
  (spv + ptx) -- `((- n 1ul))`, `(3 2)`, `(1 2 3)`, lane `1`, `(wg)`.
- **IR checked by hand.**  Spec 23: two global counter cells and two local flag cells in the signature,
  two `atomicrmw add` tickets, each election's fence / barrier / ticket / barrier sequence after the
  previous one's merge.  Spec 08: the election is `icmp eq %local_linear_id, <x + lsx*y>` behind
  `3 < lsx` and `1 < lsy`; no comparison against `LocalInvocationId`.  193/51: no `GlobalOffset` read.
- **IR corpus** (122 specs that use the family, grid-reduce!, reduce-vec, reduce-workgroup or the
  r-t-*-0 forms; 4 modes, 855 files): byte-identical except 193/51 and 193/52, the two respelled specs.
  So the grid-reduce! refactor onto `%last-workgroup-ticket-form` is inert, and so is every one-id use.
- **Hoist corpus** (766 TEST-HOIST specs, L0 + CUDA, 2653 files; drive-letter case normalised): only
  3-D launches changed (193/52, 227/01, 227/02), plus the 227 specs that now compile, plus one baseline
  flake (219/04 CUDA: "Access is denied" on a temp file under parallel load).
- **Suites:** unit 398/398; negative 535/535; spec runner on 227 and 193, default, `--debug`,
  `--single-pass` and `--differentiate`: 18/18 and 29/29 each.
- **CUDA metal (2026-12-24, H100 80GB HBM3, branch at 4f67828c, `run-on-pod.sh ... when-thread`):**
  24/24 passed, every CUDA hoist executed (the 37 skips are all L0 or default-pass).  The filter
  covered 175/06-07, 193/50-52 and 227/01-09, 20-24.  Buffers match BMG exactly: 01
  `222 222 444 3`, 02 `64 33 18 3` (the predicted pre-fix CUDA numbers were `122 122 144` and
  `16 1 2`), 20-24 `16 16 3 3`, `16 7 16 3`, `3 2 1 0`, `16 11 12 3`, `16 11 12 3`.  Before
  renting, all 20 CUDA hoists passed `nvcc -c` and `ptxas -arch=sm_90` in the local
  `nvidia/cuda:12.4.1-devel` image (`put_temp_files_here/227/metal/nvcc-check.sh`).  The pod ran
  for 7 minutes at $4.39/hr and was confirmed terminated.
- **Pre-existing, independent:** `193/logging-output.unit.lisp` fails when the runner loads unit tests
  under `--differentiate` ("the die lowering changed").  None of the five specs it compiles uses a
  227-changed form (they are the die / assert / output specs), so this is about the unit file
  compiling with differentiation on, not about 227.  (The 193 `--differentiate` spec pass above ran
  with `--skip-unit-tests`.)

`tests/ci-stop.txt` is still `226-working-FNO`.  Moving it to 227 is Chris's call (see the outcome
section).

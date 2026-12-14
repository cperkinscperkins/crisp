In this endeavor I hope to finish the soa-vector work.  Primarily this will be supporting autodifferentiation for soa-vectors.

Note that in endeavor 222, nearly all the tests have ;; SKIP-WITH[--differentiate] directives.  Hopefully by the end of this endeavor, none of them will have that anymore.

Also note that autodiff is very easy to get "trapped" in and fail to see the forest for the trees. Back when we were working on MMA, we had a variety of different forms to support (prefetch, warp specialization, pipelining and more). But these forms mostly changed how data was moved, exactly, but made no fundamental change to the algorithm being performed. In other words, the deriviative kernel for the most basic unoptimized MMA would work perfectly well for the most optimized one.  And we have VJP shortcut definitions support etc.  But sometimes you would get fully engrossed in calculating the reverse derivative, forgetting that simpler alternatives and shortcuts were available. Anyway, I'm not sure for soa-vector if that will happen, but it's good to keep in mind.

## The forest (2026-12-12)
A soa-vector of `S` is, mathematically, one vector per member sharing one buffer.  Two existing
facts make the derivative fall out with no new math:
- **222 D3**: in analysis `(x~ sv i)` is `(~ (x~ sv) i)` -- a vector read through a member view.
- **138's rule** (autodiff.lisp `%ad-view-constructor-p` / `%ad-view-adjoint`): the adjoint of a
  view is the same view of the adjoint.

So the backward of `(x~ sv i)` is "accumulate into `(x~ sv_GRAD i)`".  The work is at the edges.

## Decisions
- **E1 (REVISED 2026-12-13). `sv_GRAD` is the same view over the 101 shadow struct:
  `(soa-vector S addr align)` -> `(soa-vector S_ADJ addr align)`.**  First cut was "same struct S"
  (Option A), with int members refused -- Chris: Crisp never refuses ints, an int input gets a float
  gradient (085).  So E1 is exactly the integer-tensor rule one level down, and it lives in
  `%promote-to-float-adjoint` (the one source of truth), which gives input grads AND output seeds.
  S_ADJ is minted for every def-struct under --differentiate; 222's layout code is per-struct, so
  S_ADJ gets its own layout / metadata / lambda.  For all-32/64-bit members the bytes are identical
  to S; only sub-32-bit members diverge.  View geometry is in elements and carries over (`:offset`
  is BYTES -- matters only if a gradient view is ever derived in-kernel).
  Side gaps noticed: `%adj-type-for-field` does not promote int SMALL VECTORS (int4 stays int4), and
  keeps `half` (a narrow-float tensor's gradient goes to float).  To probe before filing.
  02 keeps `(soa-vector sample)` for sv_grad: sample_ADJ does not exist in the default pass, and for
  an all-float struct the layout is identical.
- **E2. ABI = the vector convention** `(A C C_GRAD &out A_GRAD)` with a soa-vector in A's place:
  `soa_sq_grad (sv out out_grad &out sv_grad)`.  Read off the metadata of the vector twin
  (093/04): `a, c, c_grad (in), a_grad (out)`.
- **E3. 222's 06 / 08 / 12 keep their structural "no &out" skip.**  06 and 12 are in-place (read
  `x~ sv`, write `w~ sv`); 08 is an int atomic.  Member writes get covered by 223 specs that have
  a real soa-vector `&out`.

## Gaps (theory, confirmed by 01 / 02 under --differentiate)
1. **Kernel boundary** -- a soa-vector param is not differentiable (`%bkg-refuse-if-nothing-
   differentiable`, macros.lisp).  01 fails: "no differentiable parameters".  Needs an `sv_GRAD`
   param of the same type; a soa-vector `&out` needs its seed the same way.
2. **Body** -- A|D runs on source BEFORE D3's rewrite and refuses `X~` (autodiff.lisp ~1130).  02
   (differentiable via `out_grad`) fails: "Function X~ is not differentiable".  Desugar the
   2-arg `(x~ sv i)` -> `(~ (x~ sv) i)` pre-A|D and teach the view rule the 1-arg member view
   (names are per struct, so the check needs the param's type -- the kernel type resolver).
   `%ad-view-adjoint` renames the base only for RING-GET today: generalise it.
3. **Harness** -- the on-metal gradient check's grammar has no soa-vector input form.  Hoist
   code, so src/hoist directly.  (The hoist harness already handles a soa-vector `&out`: 02.)

Probe separately: 222/13 (scratch soa tile read across threads after a sync -- the cross-thread
pattern A|D cannot see).  Expected to fall out: 11 get-struct, 09 mixed layout, 14 templated.

## Gap 1 -- DONE in the overlay (2026-12-13), but blocked by BUG 186
First theory (sv exploded as a record, since soa-vector IS a def-record template) was WRONG: probe
(put_temp_files_here/223/probe-predicates.lisp) -- every boundary predicate is NIL; sv passes the
record explosion untouched and `differentiable-non-rec-p` simply did not list it.
Overlay (crisp-compiler-overlay.lisp): `%223-soa-vector-adjoint-type` (new), `%promote-to-float-
adjoint` (+ soa branch), `%compute-backward-kernel-params` (soa is differentiable; its _GRAD type
via the promote).  01 now gets `soa_sq_grad (sv out out_grad &out sv_grad)`, sv_grad :
`(soa-vector sample_ADJ :global :compact)`, and stops at gap 2 (`W~ is not differentiable`).
**Regression:** 222/02-out-param-metadata under --differentiate (was PASS): its backward's s_grad
pointer slot is `(c-pointer :address-space ADJ)` -- **BUG 186**: a struct name with `_` cannot be
the element of any vector / tensor / soa-vector (the mangled name is split on every `_`).  S_ADJ
always has one, so BUG 186 blocks E1.  Fix it before gap 2.

## BUG 186 fix (overlay, 2026-12-13) -- Option 1: record the tokens at mangle time
`mangle-template-struct-name` records each name's tokens in `*186-mangled-name-tokens*`;
`unmangle-template-struct-name` uses them when present, else splits on `_` as before.  A param's
tokens (`%186-param-tokens`): a recorded mangled name -> its tokens (POINT_FLOAT still regroups by
arity); a registered type (def-struct / alias, e.g. MY_PT, SAMPLE_ADJ) -> ONE token; else the old
split.  Reconstruction is untouched, so a name whose parts have no `_` unmangles exactly as before.
Not covered: the user-level `NAME-TYPE` helper macro (templates.lisp:171) formats its own name --
a macro, cannot be overlaid; it falls back to today's split.
Verified: the repros compile, and `my_pt` IR == `pt` IR byte for byte (modulo module name), for
both vector and soa-vector.  222 --differentiate back to 23/23 (02's validator PASS).
Proof that it is otherwise inert: IR corpus A (without 186) vs B (with), then unit / E2E / negative.
RESULT: 9172/9180 byte-identical, no exit code changed; the 8 that differ are 10 DEAD loads in the
101 struct-boundary backward, now typed `%S_ADJ` instead of `%S` (BUG 186 was live there, harmless).
Unit 392/392, E2E 1913/1913, negative 525/525.  Regression spec 03 (underscore struct, on metal).

## Gap 2a -- member READS: DONE in the overlay (2026-12-13)
`%gbw-float-tensor-inputs` takes soa-vector inputs; `%223-soa-member-read-parts` /
`%223-handle-soa-member-read-backward` + one clause in `%handle-single-value-backward`;
`%gbw-emit-input-grad-writes` treats a soa-vector like a tensor (no scalar `SV_GRAD := SV_ADJ`
epilogue -- that was "Type mismatch! Expected SOA-VECTOR_SAMPLE_ADJ_GLOBAL_COMPACT but inferred FLOAT").
PROVEN from 01's PTX (no `opt` here; `--differentiate` + `--hoist` are refused together):
`3g` -> atomic add at sv_grad + 4(offset/4 + PITCH) + 4 start + 4i  (= sv_grad.w[i]);
`x g` twice -> sv_grad + offset + 4 start + 4i (= sv_grad.x[i]), so 2xg.  The forward read of w is
dead-code-eliminated (d/dw does not depend on w).  Note: two reads of x = two atomics (the tensor
rule is per read too) -- a later optimisation, not a bug.
--differentiate: 222 23/23, 223 3/3 -- BUT 02's "pass" is HOLLOW, see 2b.

## Gap 2b -- member WRITES into a soa-vector &out: SILENTLY ZERO today
02 (writes `(set! (x~ sv_grad i) ..)`, sv_grad an &out soa-vector) compiles under --differentiate,
and its backward multiplies both adjoints by 0.0 -- the seed sv_grad_GRAD is never read.
`%gfw-process-set!` (autodiff.lisp:1664) knows only `~` places: (~ OUT i) -> v_adj += (~ OUT_GRAD i);
(~ IN i) -> refused; ANYTHING ELSE -> `(t nil)`, silently.  The only thing that would have caught it
is the on-metal gradient check (gap 3) -- which is why gap 3 matters.

## Gap 2 -- plan (as first written)
For a tensor input, the backward of `(~ A i)` is `(atomic-add! (~ A_GRAD i) adj)`
(`%handle-tilde-backward`).  A soa member read is the same with the member accessor in place of `~`:
`(x~ sv i)` -> `(atomic-add! (x~ sv_GRAD i) adj)`.  No desugaring, no views; S_ADJ has the accessors.
1. `%gbw-float-tensor-inputs` also takes soa-vector inputs (also keeps sv from minting a SCALAR
   adjoint -- the line-996 guard in `%handle-single-value-backward`).
2. One clause in `%handle-single-value-backward`'s cond (the one whose last clause refuses): a 2-arg
   `(m~ sv i)`, sv a soa-vector input, m a member of S (`%soa-find-member`).
Later: writes into a soa-vector `&out` (seed read `(m~ out_GRAD i)`), `loop-soa-stride` in the stride
pre-pass (the resolver there is built from inputs only), get-struct (11), scratch soa tile (13),
small-vector members (atomics on float4?; BUG 183 blocks defining them).

## Specs
- **01** `soa_sq`: soa-vector in, float vector out, `out = x*x + 3w`.  On metal: 0 4 10 18.
- **02** `soa_sq_grad_by_hand`: the backward of 01 written by hand with the E2 ABI -- the oracle
  and the shortcut.  On metal (L0): sv_grad.x 0 2 8 18, sv_grad.w 0 3 6 9.
- `tests/ci-stop.txt` -> `223-soa-vector-autodiff`.


## Gap 2b DONE -- member writes into a soa-vector &out
Overlay `%gfw-process-set!` + `%223-soa-member-place-parts` (autodiff.lisp).  A new clause after
the `~` one:
- `(set! (m~ OUT i..) v)`, OUT a soa-vector OUTPUT: `v_adj += (m~ OUT_GRAD i..)` (the seed's type
  is already `(soa-vector S_ADJ ..)` from gap 1, so S_ADJ's accessor reads it).
- `(set! (m~ IN i..) v)`, IN a soa-vector INPUT: refused, the `~` message ("kernel mutates input
  parameter SV via (set! (x~ SV ...) ...)").  Probe: put_temp_files_here/223/clash/w1.crisp.
- The types come from `*195-ad-param-types*` (param -> type, inputs AND outputs), which
  generate-backward-walk already binds -- so no change to `%generate-backward-kernel-ast`.
- Same `(symbolp val)` guard as the `~` clause: a LITERAL written into an input is not refused,
  for `~` either (w2.crisp, plain vector: compiles).  Pre-existing; not touched.

PTX of 02's backward after the fix: the seeds are read from dsv_GRAD (x at its start, w at +PITCH);
sv.x gets `g * 2 seed_x` (atomic, sv_GRAD), dout gets `3 seed_w + x * 2 seed_x` (dout_GRAD).

## BUG 187 found on the way (NOT soa-specific) -- params named <P>_grad
02 first named its params `out_grad` / `sv_grad`.  Crisp symbols are case-insensitive, so in 02's
OWN backward the input `out_grad` IS the generated gradient-of-`out` `OUT_GRAD`; the later binding
wins and the primal read `g` came from the &out gradient buffer (param 40, not 13).  Reproduced with
plain vectors (clash/c1.crisp).  Logged as BUG 187 in plan/bugs.md, candidate fix (refuse, naming
both) NOT agreed or applied.  02 renamed: `dout` / `dsv`.

## Gap 3 DONE -- VERIFY-AUTODIFF with soa-vectors (tests/, edited in place)
The runner is test code loaded lazily in cl-user, after the spec-runner overlay, so it is edited
directly (as every endeavour before did).  Grammar:
- `soa=sv` + `sv.x=[..] sv.w=[..]` (every member once, equal lengths) + `at.sv=I` (perturbs EVERY
  member at I) + `expect.sv.x=..`.  An int member is written as int32 and not finite-differenced
  (as a struct's int field); its float gradient is still read and expect-able.
- `output-soa=dsv:4`: the output is a soa-vector; f = sum of all members' elements (output-vec's
  all-ones convention); the seed is ones in every member of the S_ADJ layout.
Mechanics: 7 args = `bind-cell-arg` (PTR BYTE_SIZE OFFSET) + 4 uint64 (START 0, LENGTH n, PITCH n,
STRIDE 1) -- runtime-agnostic.  Layouts are the compiler's own `:soa-layout` plans read from the
backward .metacrisp (`%vad-read-soa-layouts`, run-specs.lisp): the param's (S) and `<name>_grad`'s
(S_ADJ), so an S_ADJ that differs from S is honoured.  Members other than 32-bit float/int/uint are
refused with a message, not mis-sized.
Files: tests/verify-autodiff-parse.lisp (`soa=`, `output-soa=`, `%vad-split-commas`),
tests/verify-autodiff-runner.lisp (`:soa-float` descriptor, `*vad-output-soa*`, helpers),
tests/run-specs.lisp (`%vad-read-soa-layouts`, wiring).

On metal (L0, BMG), `--differentiate --filter=223`: 3/3.
- 01 / 03: sv.x analytical 6.0 (FD 5.9986), sv.w 3.0 (FD 2.9984).
- 02 (soa OUTPUT): sv.x 4.0 (FD 3.9978), sv.w 0.0, dout 9.0 (FD 9.0027).
Controls:
- 01 with `expect.sv.x=7.0` -> FAIL (analytical 6.0 expected 7.0).
- 02 with the gap-2b overlay block REMOVED (rebuilt, then restored byte-identical and rebuilt) ->
  FAIL: sv.x analytical 0.0 vs FD 3.998, dout 0.0 vs FD 9.003.  The check sees the silent zero.
Shared-path checks (runner): `--differentiate` 056 12/12, 103 2/2, 124 23/23, 145 19/19.
Corpus (`--differentiate` only, 1358 specs; C = now vs B = after BUG 186, before gap 2a): 1350
byte-identical; the 8 that differ are ALL soa specs -- 222/01 03 05 07 09 10 and 223/01 02 -- and
every one went exit 1 -> 0 (they now compile under --differentiate).  No exit code went the other
way.  Unit 392/392.

## Next
- The 222 specs that now compile under --differentiate (01 03 05 07 09 10) still carry the D12
  SKIP-WITH.  Remove each only with an on-metal VERIFY-AUTODIFF that passes -- compiling is not a
  gradient (02 compiled and was zero).
- 11 get-struct, 12 loop-soa-stride, 13 scratch soa tile, 14 templated; int / sub-32-bit members.
- BUG 187: decide the fix.

## Specs (updated)
- **01** `soa_sq`: soa-vector in, float vector out.  Metal 0 4 10 18; VERIFY-AUTODIFF (L0) 6 / 3.
- **02** `soa_sq_grad_by_hand (sv out dout &out dsv)`: 01's backward by hand -- and a soa-vector
  OUTPUT.  Metal dsv.x 0 2 8 18, dsv.w 0 3 6 9; VERIFY-AUTODIFF (L0, output-soa) 4 / 0 / 9.
- **03** `soa_sq_underscore`: BUG 186 regression (struct my_pt).  Metal 0 4 10 18; VERIFY-AUTODIFF 6 / 3.

## Sweep of the 222 D12 skips (2026-12-13)
| 222 spec | what | status |
|---|---|---|
| 01 param-metadata | constant out | skip REMOVED; VERIFY-AUTODIFF (L0) zero gradient |
| 03 align-params | 2 soa inputs (:compact-offset, :strided), constant out | skip REMOVED; zero gradients.  Nonzero offsets proven by 223/05 |
| 05 member-get | out = x + w | skip REMOVED; VERIFY-AUTODIFF 1 / 1 |
| 07 member-view | (w~ sv) view + loop-vector-stride, 2 &outs | skip KEPT: member views are a SILENT ZERO (223/04) |
| 09 mixed-layout | char/float/double members, double out | skip KEPT: BUG 188 (f64 atomics into float gradient members); runner lacks char/double |
| 10 properties | footprint~ etc., ulong out | skip KEPT for now: backward has no stores at all (zero by construction); VERIFY-AUTODIFF cannot read a ulong output |

New 223 specs: **04** member view (FAILS on metal: analytical 0.0 vs FD 2.5 / 3.0), **05** two soa
inputs (PASS: 2.5 / 1 / 0 / 2).

### Member views -- silent zero, why
`(let ((ws (w~ sv))) .. (~ ws i) ..)`: `(~ ws i)` reaches `%handle-tilde-backward`; ws is not a view
alias (`%ad-view-constructor-p` knows ring-get / make-matrix|vector|tensor|cell only), not a tensor
input, not a scratch tile -> the last branch, a SCALAR `WS_ADJ += adj`.  The binding `(ws (w~ sv))`
then takes the 1-arg accessor path, which knows no soa-vector.  Nothing reaches SV_GRAD.
222/07 compiled under --differentiate (corpus C) -- hollow, like 02 before gap 2b.

### BUG 188 (general) found via 09 -- see plan/bugs.md

## Member views FIXED, BUG 188 FIXED (2026-12-13)
**Views** (overlay `%223-canonicalize-soa-member-views`, called from an overlaid
`%generate-backward-kernel-ast` on the prepared body, before ANF): the inverse of 222 D3 in the AD
path only -- `(let ((ws (w~ sv))) .. (~ ws i) ..)` -> `(w~ sv i)`, reads and set! places alike, so
gaps 2a / 2b do the rest (a view of a soa &out is a member write).  Params AND outputs with their
types come from the kernel signature.  Conservative: ws must be the car of exactly one cons (its LET
binding -- never rebound, never a loop variable), never set!, and sv never rebound; otherwise logged
and left alone.  The ws binding stays (the stride expansion uses it for the extent).
223/04 on metal: sv.x 2.5 (FD 2.4986), sv.w 3.0 (FD 3.0003) -- it was 0.0 / 0.0.

**BUG 188** (plan/bugs.md): `%188-narrow-to-grad-elem` -- `(to-float adj)` when the chain is double
and the gradient element is float; in `%handle-tilde-backward`'s two tensor-input atomics and the
soa member read (element type from S_ADJ, `%223-soa-grad-member-type`).

**Runner** (tests/, in place): soa members may now be char/uchar/short/ushort/int/uint (no FD),
float/double (FD; a double gradient member is read as a double); `output-elem=double` for a vector
output (`*vad-output-double*`, `%vad-bind-double-vector` -- bind-vector-arg hardcodes 4-byte elements).

**Specs**: 223/06 BUG 188 regression (plain vectors, odd index) 8.0; 222/09 gets its check
(c 1 by expectation, f 1, d 1) and loses its skip; 222/07 loses its skip (twin 223/04 + PTX: seed*3,
narrowed -- its ulong output makes the chain double -- atom.add.f32 into sv_GRAD.w).
Controls: narrowing disabled (temporary appended override, rebuilt, then restored byte-identical and
rebuilt) -> 223/06 2.25 vs 8, 222/09 f 1.875 vs 1: FAIL.  04's control is its own earlier 0.0.
Regression (--differentiate): 222 23/23, 223 6/6, 056 12/12, 103 2/2, 124 23/23, 145 19/19.
Corpus D vs C (--differentiate, 1358): 1356 identical, no exit-code change; 222/09's diff is exactly
its two float-member atomics (double -> fptrunc + float); 222/07's backward now HAS an atomic (C had
none).  Unit 392/392.

Skips left in 222: 06 08 12 (structural, no &out); 10 (properties only, ulong out -- backward has no
stores; the runner cannot read a ulong output: Chris to decide); 11 13 14 (later steps).

222/10: skip REMOVED (Chris agreed) -- gradient zero by construction; backward PTX has no store / atomic.  --differentiate 1/1.

## 222/11, 13, 14 (2026-12-13) -- three different gaps
**11 get-struct -- DONE.** `%223-canonicalize-soa-get-struct`: `(s (get-struct sv i))` + `(x~ s)` ->
`(x~ sv i)`, binding dropped.  Sound only because sv is an INPUT (read-only under --differentiate,
so the copy never goes stale).  Conservative: s bound once, never set!, used ONLY as (m~ s); sv
never rebound; i an integer or a symbol bound at most once and never set!; the LET must keep a
binding.  A copy that is written (`(set! (x~ s) ..)`, put_temp_files_here/223/g5/gs-set.crisp) keeps
the honest "GET-STRUCT is not differentiable".  On metal: x 1, w 2.  Skip removed.

**13 scratch soa-vector -- DONE.** Shortcut: reuse the scratch-VECTOR derivative.
`%223-canonicalize-scratch-soa-vectors` splits `(tile (make-scratch-soa-vector S N))` (or its
%soa-over-scratch expansion) into one `(make-scratch-vector TYPE N :address-space AS)` per member,
`(m~ tile i)` -> `(~ tile__M i)` -- the backward kernel's scratch is its own to lay out.  223/08 is
the baseline (the same cross-thread dataflow through two plain scratch vectors): 3.0 on metal.
Conservative: tile bound once, never set!, used ONLY as (m~ tile i ..) (no views / properties /
arguments), no new name already in the body.  On metal: 3.0 (FD 2.9993).  Skip removed.

**14 templated -- PARTLY.** A soa param of a def-function is now a gradient HANDLE
(`%crisp-handle-param-type-p` + `%collect-tensor-param-info` -> &out (soa-vector S_ADJ ..)); before,
222's def-record registration SROA'd it into six scalar adjoints.  Plus the A2 activity rule: an
indexed accessor (m~ obj i) propagates nothing, as ~ -- otherwise the ulong index got a DOUBLE
gradient slot.  223/07 (templated sum-xw, EXPLICIT gen) on metal: 8.5 / 3.0.
Still blocked, skip kept with an accurate reason:
- BUG 189 (general, logged): integer return / active integer param at a sub-function boundary ->
  DOUBLE vs FLOAT.  length-of returns a ulong.
- IMPLICIT template instantiation: the kernel's backward is macroexpanded in the signatures pass,
  BEFORE the forward analysis instantiates sum-xw for `sample`, so it is built from the template's
  OPTIMISTIC pre-registration (%pre-register-differentiable-fns, analysis/core.lisp: every param a
  scalar delta, no tensor indices).  Candidate fix: read the template's declared param types
  syntactically there (soa / vector / tensor / cell heads -> tensor indices; concrete int params
  through the activity check).

Corpus E vs D (--differentiate): 1350 identical; 11 and 13 exit 1 -> 0; 222/01 02 03 04 10 differ
ONLY in the def-function-level `_grad` companion of the kernel body (now `&out soa S_ADJ` instead of
six record-slot deltas) and, in 04, 90 dead S_ADJ property-accessor instances -- no backward KERNEL
changed.  Regression (--differentiate): 222 23/23, 223 8/8, 056 12/12, 103 2/2, 124 23/23,
145 19/19, 137 5/5, 175 82/82.  Normal: 222 23/23, 223 8/8.  Unit 392/392.

## BUG 189 fixed: the sub-function call boundary converts adjoint types (2026-12-13)

222/14's `length-of` returns a ulong, so its companion's seed `T_GRAD0` is DOUBLE; a float-chain
kernel passed a FLOAT adjoint.  Same class, three shapes, none soa-specific:

| spec | shape | before | after (L0 metal) |
|---|---|---|---|
| 223/09 | active ulong PARAM, float chain | "Expected FLOAT but inferred DOUBLE" (delta) | 2.0 = FD |
| 223/10 | ulong RETURN, float chain | no overload `LEN-OF_GRAD` (seed) | 1.0 = FD |
| 223/11 | float return, DOUBLE chain | no overload `SCALE-BY_GRAD` (seed) | 3.0 = FD |

`%emit-sub-fn-backward` (overlay) now reads the companion's OWN signatures from `*function-table*`:
each seed goes in at its `T_GRAD<i>` type, and a DOUBLE delta is narrowed into a FLOAT caller
adjoint.  First try stored the types in `*differentiable-functions*` -- keyed by NAME, so with
overloads (001/03: int and long `ADD-TWO`) it described the wrong one and silently dropped 001/03's
int `ADD-THREE_GRAD`; the corpus caught it.  Where overloads disagree, nothing is converted (as before).

Evidence: positive control (fix removed: 09/10/11 all fail to compile).  Corpus vs E: 1352 identical;
5 specs (052/23, 052/27, 081/07, 101/05, 101/06) each GAIN the kernel body's function-level `_grad`,
which BUG 189 had silently unregistered (unused; pure additions); 222/14's error moves on.
Regression under --differentiate: 052 21/21, 081 7/7, 101 6/6, 124 23/23, 222 23/23, 223 11/11.
Unit 392/392.

222/14 keeps its skip, now for ONE reason: the IMPLICIT instantiation of `sum-xw` (S deduced as
`sample`) comes after the kernel's backward was built from the template's optimistic
pre-registration.  A probe copy of 14 with an explicit `(gen-sum-xw sample)` passes on L0:
x 1.0, w 1.0 = FD.  For comparison, a template over `(vector T ...)` is not deduced at all, even
forward -- `gen-` is required there.

## The &out twins of 222/08 and 222/12, and BUG 187 refused (2026-12-13)

222/06, 08 and 12 change their soa-vector in place, so they have no `&out` and no backward; their
skips stay.  Each operation got an `&out` twin, because "no backward" had also meant "never
differentiated" (06's member `set!` is already 223/02).

| spec | operation | before | after (L0 metal) |
|---|---|---|---|
| 223/12 | `loop-soa-stride` | "Function SET! is not differentiable" | x 12.5, w 3.0 = FD |
| 223/13 | `atomic-add!` on soa members | compiled; **analytical 0.0 vs FD 2.0** | x 2.0, w 0.0 = FD |

- **loop-soa-stride.**  The forward analyzer rewrites it to `(loop-vector-stride (m1~ sv) (i) ...)`;
  the syntactic backward walk never saw that.  `%223-canonicalize-loop-soa-stride` applies the same
  rewrite to RAW-BODY, before `%bkg-prepare-body` -- which macroexpands `loop-vector-stride` (the
  first attempt ran after it, and ANF treated the unexpanded loop as a call).
- **member atomics.**  `%175-vjp-atomic-linear` knew only `(~ OUT i)` and DECLINED `(v~ out 0)`;
  nothing else handled it -- a fourth silent zero.  The overlay adds the member place, through
  gap 2b's `%223-soa-member-place-parts`: `x_adj +/-= (v~ OUT_GRAD i..)`; an input place is refused.
  13 also has an `int` member in the output (the integer atomic is inert); the VERIFY-AUTODIFF
  runner now allows integer members in `output-soa` (left out of f, seed 0 -- docs/tests.md).
- **BUG 187** is refused: a parameter spelled `<P>_GRAD` for another parameter P.  Error spec
  223/errors/01; the renamed kernel differentiates.
- Corpus (--differentiate, 1358 specs) vs before: 1358 byte-identical.  Error suite 526/526.

**Half / bfloat16 members (BUG 191 -- FIXED, see below).**  A probe with `(def-struct hs (x float) (h half))` as a
soa input compiles cleanly on both targets, and is wrong: the gradient struct keeps `h` HALF, but
its scatter is `atom.global.add.f32` at a 2-byte stride (BUG 188's shape).  Endeavour 163's policy
(16-bit weights, 32-bit gradients) says the gradient member should be FLOAT.

## BUG 191 fixed: 16-bit float members get a float gradient member (2026-12-13)

- **One root cause, two symptoms.**  `%adj-type-for-field` (the 101 shadow struct) passed every
  float type through, so `S_ADJ` kept a `half` / `bfloat16` member 16-bit.  For a soa input that
  was a silent corruption (an f32 atomic into a 2-byte array); for a plain struct param it was a
  refusal ("Expected HALF but inferred FLOAT").
- **Fix (agreed):** a half / bfloat16 member, directly or as a brand's base, gets a FLOAT shadow
  member, as endeavour 163 already does for 16-bit tensor and scratch elements (16-bit values,
  32-bit gradients).  It uses 163's own predicate, `%crisp-narrow-float-scalar-p`.
- **Specs:** 223/14 (half) and 223/15 (bfloat16).  On L0/BMG, x 2.5 and h/b 3.0, both exactly equal
  to FD (the values and the step h=0.25 are exact at 16 bits).  Without the fix both fail: the
  runner refuses a 16-bit gradient member.  The SPIR-V needs no 16-bit extension.
- **Harness:** the `soa=` grammar writes half / bfloat16 members as 16-bit encodings and
  finite-differences them.  A gradient member must be float or double, which also guards against
  this bug coming back.  `output-soa` refuses 16-bit members.
- **Not covered on metal:** a plain struct with a half field.  It compiles and its PTX is right
  (`PS_ADJ = {float, float}`), but the `struct=` grammar assumes 4-byte fields.
- **No L0 host run for 14/15:** the host generator emits `half h;` in the C++ struct (BUG 192,
  forward only).
- Corpus (--differentiate, 1358 specs): 1357 byte-identical; 222/04's `MIX_ADJ` becomes
  `{float, float, double}`.

## On NVIDIA: 222 and 223 on an RTX 4090 (2026-12-13)

One pod-session rental, at commit 04fb17b9 (origin/soa-vector-AD): an RTX 4090 (sm_89, driver
595.112.07), about 3.5 minutes at $0.89/hr.  The pod was confirmed terminated and no pods were left.
Batch: `put_temp_files_here/223/cuda/run-batch.sh`.  Logs: `put_temp_files_here/223/cuda/results-222346/`.

- **Normal pass:** 39/39.  All 23 CUDA host runs (TEST-HOIST[CUDA]) passed; the L0 and SPIR-V
  checks skip on the pod.
- **--differentiate:** 39/39.  All 21 gradient checks passed on CUDA, with the same values as on
  BMG: 14 and 15 exact, and 12 and 13 identical to the L0 numbers.  The error spec 223/errors/01
  refuses as expected.
- **How the gradient checks reached CUDA:** a bare `VERIFY-AUTODIFF:` never selects CUDA (147), and
  the runner takes one per spec.  So the pod's own clone pinned them to `[CUDA]` with sed and
  committed it there, never pushed.  The repo's specs still check on L0 only.  Permanent NVIDIA
  gradient coverage would need either `[CUDA]` twin specs or a runner that takes several
  VERIFY-AUTODIFF lines per spec.

## Folded into src (2026-12-13)

The compiler overlay is folded into src/autodiff.lisp, src/macros.lisp and src/mangling.lisp: 49 forms, copied
verbatim by a script (`put_temp_files_here/223-fold/fold.py`).  The overlay is back to its main-branch content.
- Duplicates: `%generate-backward-kernel-ast` had 4 copies and `%223-handle-soa-member-read-backward` had 2.
  The LAST copy of each was taken.  Each later copy contains all the fixes of the ones before it, so no earlier
  copy was still live.  There were no capture wrappers.
- New helpers sit in front of the function that leads their group, under nine `Endeavour 223` banners that
  point here.  Replaced functions were swapped in place.
- gen-specials now proclaims `*186-mangled-name-tokens*`, plus two 222 globals that had never been proclaimed
  (`*soa-vector-physical-width*`, `*soa-vector-property-names*`).  The hand-folded tail of specials.lisp is
  unchanged.
- Proof: a corpus of 2537 IR jobs (every non-error spec, plus a `--differentiate` run of each) and 305 CUDA hoist
  jobs, compared before and after the fold.  Byte-identical with the overlay emptied, and again after the
  specials were regenerated (the second run differs only in the source path embedded in the .metacrisp).
  Unit 392/392, E2E 1927/1927, negative 526/526.
- reference.md, call_graph.md and the globals matrices were regenerated.

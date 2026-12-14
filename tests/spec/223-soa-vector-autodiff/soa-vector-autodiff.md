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


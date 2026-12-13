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
- **E1. `sv_GRAD` has the SAME struct and layout as `sv` (Option A).**  Not the 101 shadow struct
  `S_ADJ` (which promotes int -> float and diverges in layout for sub-32-bit members).  Reuses the
  222 layout, metadata and C++ lambda unchanged; int members' gradient slots stay zero.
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

## Specs
- **01** `soa_sq`: soa-vector in, float vector out, `out = x*x + 3w`.  On metal: 0 4 10 18.
- **02** `soa_sq_grad_by_hand`: the backward of 01 written by hand with the E2 ABI -- the oracle
  and the shortcut.  On metal (L0): sv_grad.x 0 2 8 18, sv_grad.w 0 3 6 9.
- `tests/ci-stop.txt` -> `223-soa-vector-autodiff`.


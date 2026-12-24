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

## Where things stand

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

## Tests

| spec | kind | today (BMG metal, 2026-12-23) |
|---|---|---|
| 01-bug173-launch-shape-3d-metal | regression: geometry the kernel sees, one axis per digit | FAIL `122 422 444 3` (expect `222 222 444 3`), exactly the predicted L0 failure |
| 02-bug173-thread-count-3d-metal | regression: threads that actually run, counted with atomics | FAIL `64 1 18 3` (expect `64 33 18 3`), as predicted |
| 03-when-group-is-metal | TDD, one id | FAIL: `Unsupported form 'WHEN-GROUP-IS'` |
| 04-when-group-is-allows-sync-workgroup | TDD, barrier inside `when-group-is` compiles (spv + ptx) | FAIL: `Unsupported form 'WHEN-GROUP-IS'` |

- 01 and 02 use a plain `(when ...)` on the linear id, not `when-thread-is`, so they hold whatever
  the spelling decision is.  On CUDA, predicted failures are `122 122 144` and `16 1 2`.  They are
  not run here: there is no nvcc locally.
- Positive controls: 03 and 04 compile (spv and ptx) with `when-group-is 2` replaced by
  `(when (= (get-workgroup-id 0) (to-ulong 2)) ...)`.  So they fail today only for want of the
  form.
- To write once the spelling is decided:
  - multi-dim `when-thread-in-group-is` and `when-group-is`
  - variable and expression ids
  - the "write ((- n 1))" error
  - the flat-form error
  - `abs-when-thread-is` (an IR claim)
  - and, if in, `when-is-last-workgroup`
- 193/51, 193/52 and 193/errors/04 change with the spelling.

Local runs need `tests/ci-stop.txt` pointed at 227 temporarily: it still says 226, so CI ignores
these until we move it.

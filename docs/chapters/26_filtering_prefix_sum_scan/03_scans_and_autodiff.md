# Scans and autodiff ✅


`+` only.  A scan's gradient is a scan of the adjoint the other way round:
- an inclusive warp / workgroup scan's input adjoint is T - (the exclusive scan of the output adjoint), and
  an exclusive scan's is T - (the inclusive scan), T being the adjoint's total;
- `scan-vec`'s is `scan-vec` of the output adjoint with `:reverse` flipped.  It is linear and needs no
  forward value, so the backward kernel never replays the forward's look-back;
- a `:total` adds the sum of its adjoints to every input's adjoint.

An in-place `scan-vec` is refused under `--differentiate`.  A min / max scan's gradient is a future
direction.


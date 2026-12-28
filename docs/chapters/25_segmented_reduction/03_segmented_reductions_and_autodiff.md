# Segmented reductions and autodiff ✅


`+` only.  The adjoint of a segment sum hands every element its segment's adjoint.  That is exact, and
needs nothing from the forward pass.  The gradient kernel uses the same partition and adds with
`atomic-add!`, with no collectives.  A min / max would need the forward's winning elements, so it is
refused.

The offsets, or the flags, must be a kernel INPUT.  A backward kernel does not yet rebuild a scratch vector
that the forward filled in (BUG 216).  Rather than give a silently wrong gradient, such a kernel is refused
under `--differentiate`.  `offsets-from-flags` is integer-only and has no gradient.






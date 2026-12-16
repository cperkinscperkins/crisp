Now that we've finished soa-vector we should be able to tackle complex numbers.

Fundamentally, complex numbers are (<T> (def-struct complex (real T) (imag T)))

Which means users can do (soa-vector C ...) or (vector C ...) or (tensor C N). Giving them a lot of flexibility. Though, with the templating, that gives us a bigger test surface to cover. 

We might want to consider a Widening one too (<T W> ...) .  We have the +! and *! ops, but I'm not sure that's realizable because we wouldn't want to store both T and W types.  


We'll want auto-differentiation support as well over the complex number, soa-vector<C> and storage handles.


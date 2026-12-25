# when-thread-in-group-is / when-group-is ✅


`when-thread-in-group-is` is much like `when-thread-is` except that instead of using the global thread id,
the local id is used instead: it elects a thread of EVERY workgroup.  One id compares `get-local-linear-id`;
a list names the thread's local coordinates.

Similarly, `when-group-is` elects a whole workgroup -- every thread of it -- by its group id.  One id
compares the linear group id, `wg0 + ng0*(wg1 + ng1*wg2)`; a list compares each `(get-workgroup-id d)`.

The ids are spelled as for `when-thread-is` (see above).

```
(when-thread-in-group-is id <expr>)
(when-thread-in-group-is (x-id y-id) <expr>)
(when-thread-in-group-is (x-id y-id z-id) <expr>)

(when-group-is id <expr>)
(when-group-is (x-id y-id) <expr>)
(when-group-is (x-id y-id z-id) <expr>)
```

#### sync-workgroup compilation issue.

Using `(sync-workgroup)` inside the scope of `when-thread-in-group-is` results in a compilation error as it would otherwise deadlock an entire workgroup.

Crisp users are strongly encouraged to use `when-thread-in-group-is` as opposed to a generic construction like  `(when (= (get-local-id) 0) ...)`  for this reason. The compiler will _attempt_ to detect the deadlock possibility in a generic construction, but due to variables, assignments, etc that guarantee is not strong. Whereas in `when-thread-in-group-is` it is a surety.

(It is also why the list form compares the linear local id with the coordinates' linear index rather than
`(get-local-id d)` directly: on SPIR-V a comparison against `(get-local-id 0)` is unreliable, BUG 079.)

`when-group-is` is the opposite case: every thread of the elected workgroup enters, so a `sync-workgroup` in
its body is legal -- provided the ids are workgroup-uniform (literals, or values the compiler can prove
uniform; see `to-workgroup-uniform` and `(declare (uniform ...))`).



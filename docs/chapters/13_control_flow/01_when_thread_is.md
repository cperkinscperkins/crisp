# when-thread-is ✅


> **Implementation status**: built (endeavour 193, respelled in 227).  One id compares the global linear id;
> a list of two or three compares each dimension's `get-global-id`.

 Oftentimes you will have kernels that are employing some parallel strategy 
(like Grid Stride, see below) but perhaps before embarking on that you might need a small bit of
initialization done by just one thread before or after the big show. Like preparing ballots for a shuffle,
or gathering up the last results of a big reduction. For this purpose `when-thread-is` can be used.
It simply surrounds its work with an implicit `(when (= someId (get-global-linear-id)) ...)` block.

```
(when-thread-is id <expr>)
;; when a multi-dimensional NDRange is used to enqueue the kernel, name the thread by coordinates
(when-thread-is (x-id y-id) <expr>)
(when-thread-is (x-id y-id z-id) <expr>)
```

#### Ids: one, or a list with one per dimension

The whole family (`when-thread-is`, `when-thread-in-group-is`, `when-group-is`, `when-thread-in-warp-is`)
spells its ids the same way:

- An **atom** is ONE id: `(when-thread-is 0 ...)`, `(when-thread-is n ...)`.  One id is the **linear** id.
- A **list of two or three** gives one id per dimension, x first: `(when-thread-is (9 5) ...)`,
  `(when-thread-is (x y z) ...)`.
- An id is any expression.  A *computed* single id goes in a list of its own:
  `(when-thread-is ((- n 1)) ...)`.  Written bare, `(when-thread-is (- n 1) ...)` would read as three
  per-dimension ids (`-`, `n` and `1`); the compiler refuses it and says to wrap it.  A one-element list is
  always one id.
- The flat spelling `(when-thread-is 3 2 ...)` is refused, with a message naming the list form `(3 2)`.
- One id in a multi-dimensional launch is the LINEAR id, and Crisp's linear ids are workgroup-major:
  `get-global-linear-id` is `flat_workgroup * threads_per_workgroup + flat_local_id`.  That equals the
  row-major index only in 1-D (and for id 0, the common case).  To name a thread by its coordinates, use
  the list form.

`sync-workgroup` inside `when-thread-is` is a compilation error: only one thread arrives.

Crisp has no global offset: the ids always start at 0.  (OpenCL's `global_offset` is SPIR-V only, so it and
an `abs-when-thread-is` that would honour it are in future-directions.md.)

Example:
```
(def-kernel k (#| some args |#)
  ;; first prepare
  (when-thread-is 0
    (let  ... ))

  ;; now do parallel grid stride
  (loop-vector-stride vec (i) 
    ...))
```


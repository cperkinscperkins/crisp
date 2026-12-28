# `filter` 📝

```
  (filter input-vec predicateF result-vec)
  (filter-soa input-soa-vec propertyExpression predicateF result-soa-vec)
```

The `filter` macro takes an input vector of type T, a predicate function `#(T => bool)`, and a vector to
hold the results.  It returns the number of matches found.  It is up to the caller to size the result
vector, but even if it is too small the returned count is correct.

```
(let ((numbers #(1 2 3 4 5 6 7 8 9))
      (result  #(0 0 0 0 0 0 0 0 0))
      (count (filter numbers #'even? result)))
  ; at this point count will be 4
  ; and result could be something like #(6 8 2 4 0 0 0 0 0)
```

The variant `filter-soa` has an additional `propertyExpression` symbol argument.  That property of the
struct `element-type` is passed to the predicate function.  The type `T` of the predicate function
`#(T => bool)` must match the type of the struct property, and both must be known at compile time: the
property referenced can't be a runtime variable.

Today the same thing is a few lines of `scan-workgroup`: see `keep_positive` above.  An order-preserving
filter over a whole vector is `scan-vec` of the 0/1 matches followed by a scatter.  It is not yet a form,
because a thread cannot read another workgroup's `scan-vec` output in the same launch.


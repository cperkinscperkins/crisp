# First Order Functions, Type Declarations ✅


- `def-function` defines a function
- `#'some-func-name` is how to refer to the function handle
- `#'(<arg-type> ... => <return-type> ...)` can be used to wrap the function type signature



```
(def-type my-vec-t (vector int :address-space :local))

;; -- count-if --
(def-function count-if (v predicate?)
    (declare (return-type ulong) (type v my-vec-t) (type predicate? #'(int => bool)))
    ...)

;; -- count-if -- 
(def-function count-if (v pred?)
    (declare #'(my-vec-t #'(int => bool) => ulong))
    ...)
```




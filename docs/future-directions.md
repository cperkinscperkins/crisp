Future Directions
=================

The original Crisp design had some features and ideas that did not make the cut for inclusion
into the 1.0 version. They are recorded here. Some of them will appear in later versions of Crisp,
and others can be held up as examples of my idiocy or serve as warnings to fools entertaining the folly
of designing their own programming language. As if the world needs another. 


constants and constant vectors / Storage Handles
------------------------------------------------

Crisp has `defmacro` support and direct literals, which serve it well for compile-time operations and definitions.

With those, Crisp already has compile-time Common Lisp execution.  There is a speculative design for compile-time Crisp execution, but it has been deferred, and may be dropped.

Note also, that when these forms are brought into Crisp, they might be redesigned such that Common Lisp forms are expected in the body expressions, as opposed to Crisp. 

### def-const 📝

`def-const` is used to define an immutable expression in global file scope that the compiler will inject in place whereever it encounters it. The Lisp practice is that `def-const` expressions have a `+` sign on either side.

In CRISP `def-const` can only be used for scalar values. It cannot be used for constant vectors (see `def-const-vec` in the next section). 
Due to inference, `def-const` expressions do not typically need type information declared, it is optional.

```
(def-const +PI+ 3.141592654)       ; type will be inferred
;OR
(def-const +PI+ 3.141592654 float) ; type is explicit
;OR
(def-const +PI+ 3.141592654)
(declare (type +PI+ float))        ; type is explicit

;; -- circle-area --
(def-function circle-area (r)
   (declare #'(float => float))
  (* r r +PI+))
```




### def-const-vec 📝

Memory in the constant address space is read only and it must be 
initialized BEFORE the kernel that wishes to use it is called. 
The host can obviously set that up and pass it as an argument to 
the kernel. Or a .crisp file can declare and initialize them on its 
own and the compiler will take care of it. 

The `def-const-vec` takes two arguments: 
- a name for the vector 
- a progn which returns the initialized vector.  Think of it as just a function that does not accept arguments.

`def-const-vec` may return only one value. It cannot return multiple const-vecs.

`def-const-vec` will usually not require a `declare` with a type signature.  The compiler should be able to
infer it in nearly all cases. 

If you want the vector to be responsive to some other calculations, have the host initialize it and pass it to the kernel as a regular argument instead.

#### Declare Use In Kernels
If anything wants to read from that vec during the execution of some kernel,
that kernel needs to add a `(use <const-vec-name>)` to its `declare` directive. 
Then it, or functions it calls, can simply refer to the const-vec, like one would a global variable.  

#### Works with SoA
Returning a `soa-vector` from `def-const-vec` is fully supported. 

#### make-vector / make-soa-vector
```
(make-vector vectorType size)
(make-soa-vector soaVectorType size)
```
In the context of `def-const-vec` there are two additional overrides available. `make-vector`
and `make-soa-vector`.  Both take the appropriate vector type, which allows you to define
element type, layout, etc and a size. 


#### Constant Vec Using Other Constant Vec

When preparing masks, sometimes the construction of one mask depends on another. So long
as all this is predeterminable at compile time, CRISP can support it.

The `(declare (use +xxx+))` declaration can be put inside a `def-const-vec` to allow it to 
refer to an earlier `def-const-vec` .  The requirement is that the named const vec in the `use`
clause MUST have been defined earlier in the translation unit. 

#### Type Function
CRISP also has two type functions for `:constant` vectors returned by `const-vec`
`(const-vec <element-type> <align> &optional length)` 
and
`(const-soa-vec <element-type> <align> &optional length)`


```
(def-type image-mask-t (const-vec uchar :compact))
(def-const-vec +image-mask-32+ 
  (let ((image-mask-vec (make-vector image-mask-t 32)))
    (dotimes (x 32)
      (set! (~ image-mask-vec x) x))
    (return image-mask-vec)))

(def-const-vec +image-mask-8+
  (declare (use +image-mask-32+))
  (let ((small-image-mask-vec (make-vector image-mask-t 8))
        (small-view  (make-vector small-image-mask-vec 2))
        (big-view    (make-vector +image-mask-32+ 2)))
    (dotimes (x 4)
      (copy-vec :from big-view :to small-view)
      (inc! (offset~ small-view) 2)
      (inc! (offset~ big-view) 8))
    (return small-image-mask-vec)))

;; -- my_image_kernel --
(def-kernel my_image_kernel ()
  (declare (use +image-mask-8+))
  ;; this kernel and the functions it calls can 
  ;; refer directly to +image-mask-8+
  ;; Better, the kernel can pass it as an argument
  ;; to those other functions.  
  (do-something-magical +image-mask-8+))

  ;; note that my_image_kernel did NOT declare that it used +image-mask-32+. 
  ;; Normally, that would mean that vec would not be prepared when the kernel is loaded
  ;; but due to the 'use' from +image-mask-8+ it will be.  So the code from BOTH def-const-vec 
  ;; will execute before my_image_kernel is loaded.
  ;; But, loaded or not, my_image_kernel cannot access +image-mask-32+ because it did
  ;; not declare use for it. 

```

#### reinterpet for other Storage Handle types

`def-constant-vec` sets up vectors or soa vectors only. If you need some other Storage Handle type
(like `matrix`) then the appropriate `make-XXXX` function to reinterpreset it.


Identity Tensor  - Kronecker delta tensor
----------------------------------------

#### identity-tensor

This is a specialization of the tensor, but is not a true tensor in that does NOT require
any vector data.  It is immutable. It is a Kronecker delta tensor. Every component is 0, except those
where all the indeces are equal, which are 1.

```
(identity-tensor-type &optional rank)
(make-identity-tensor rank)
(is-identity-tensor? someTensorView) ;; can be called on any tensor
```


make-implicit-XXXX
------------------


#### make-implicit-XXXX 📝

```
(make-implicit-cell <ID> cellType &key name msg)
(make-implicit-vector <ID> vectorType &key name msg)
(make-implicit-matrix <ID> matrixType &key name msg)
(make-implicit-tensor <ID> tensorType &key name msg)
```

Do you think the Crisp scratch memory or logging systems are cool, but you could do better?
Knock yourself out, deviant!  The `make-implicit-XXXX` allows you to Side Channel any Storage Handle for any 
purpose.  The `<vectorType>` et al must be complete, but it doesn't otherwise need to capture any particular
size requirement.

The `<ID>` are tracked. If the Crisp compiler sees two `make-implicit-XXXX` invocations with the same
`<ID>` for a given Storage Handle type, it will assume they are the same and only side channel enqueue one thing.

In the example below, this function, if called by a kernel, would cause two additional float array pointer to 
be hoisted, plus a pointer to a unsigned long array.  

```
(def-type float-vec (vector float :align :compact :address-space :global))
(def-type ulong-vec (vector ulong :align :compact :address-space :global))

;; -- calc-final-result --
(def-grid-function calc-final-result (x y &out A)
  (declare #( ulong unlong &out float-vec => nil))
  (let ((gamma-1 (make-implicit-vector :gamma-1 float-vec :msg "Gamma Squad should provide these"))
        (gamma-2 (make-implicit-vector :gamma-2 float-vec))
        (haversine-3 (make-implicit-vector :haversine ulong-vec  :name "haversine")))
      ...))
```

Note that there is a matching `marshall-implicit-XXXX` for marshalling these. It is comparable to `marshall-scratch-XXXX`.


## Device Vector Swizzles.

Device Vectors use the `##(...)` notation ( `##(x y z w)` ) and they ARE part of Crisp 1.0

But Swizzles have not yet been realized. They are low priority:

#### Swizzles 📝
Furthermore, Crisp supports "swizzles" (like `xyyy~`)

```
(let ((my-svec ##(5 6 7 9))
      (all-six          (yyyy~ my-svec))
      (tail-part      ##(0 0)))
  (declare (type my-svec short4) (type tail-part short2))
  (set! (xy~ tail-part) (zw~ my-svec))
  ; OR
  (set! tail-part (zw~ my-svec))
   ...  )
```


First Order Function Advanced Type Declarations
-----------------------------------------------

- `(type-signature-of #'someFunction)` can get the type signature of a function
- `(return-type-of #'someFunction)` can get the return type of a function. 



Mabye Type
----------


### Maybe Type 📝

GPU Kernels do not support exceptions. Many operations that would be segfaults on a CPU 
(like reading past the bounds of allocated memory) are simply ignored by GPU kernels.  
These can make error handling challenging, negatively impacting both correctness and performance.
Crisp provides a "maybe" type which gives developers a simple way to define and handle error states. 
The maybe type automatically interoperates with the electable kernel logging mechanism, 
helping both correctness and debugability.

#### maybe and result 📝

`maybe` is a type expression that can wrap other types.  
`maybe` means that if it has no error, the function will return a value of that type.

The compiler handles the unwrapping of the `maybe` tuple for you, 
so the code that encounters the `maybe` remains clean. 
In reality, the function will return a tuple with :OK in the first position 
and the successful value(s) in the subsequent one(s). 
If there is an error, :Err will be in the first position no value.
But this is an implementation detail.

`result` is a special form that takes as its first argumment either
the keyword :OK or :Err.  When :OK, then the subsequent args match the type
of the maybe expression and are the return value(s).  
When :Err then you can pass a message string as second argument and that may appear
in the log if compiled with `--logging-output`. Otherwise it will
be compiled away. There is no performance penalty for any :Err message
or message handling without `--logging-output`.


In the example below, we have a function divides numbers safely. 
It uses `maybe` in the type signature and `result` to return the 
result or error.

```
(with-template-type (T)

  ;; -- div-safe --
  (def-function div-safe (dividend divisor)
    (declare #'(T T => (maybe T)))
    (if (= divisor 0)
      (result :Err "division by zero")
     (result :OK (/ dividend divisor)))))
  
```

#### let-maybe 📝

`let-maybe` is a binding environment that makes working with `maybe` types much easier.  
```
; Example 1

;; -- math-1 --
(def-function math-1 (a b)
  (declare #(long long => long))
 (let-maybe ((m1 (div-safe 10 a))
             (m2 (div-safe 20 b)))
          (+ m1 m2)
    :Err
       0))

; Example 2

;; -- math-2 --
(def-function math-2 (a b)
  (declare #(long long => (maybe long)))
 (let-maybe ((m1 (div-safe 10 a))
             (m2 (div-safe 20 b)))
          (+ m1 m2)))
```
Examining the above, if neither `a` or `b` are 0, then the results of the two divisions are added together and the sum is the value returned by both functions.

In Example 1, if `a` is 0, then `div-safe` will return `(result :Err)`  and the `let-maybe` will then return the expression that follows `:Err` . 
But in Example 2, where there is no `:Err` clause,  the `let-maybe` would return the `result` it got from `div-safe`.
And, aligned with that, note the return type of `math-1` is `long` whereas in `math-2` it is `(maybe long)`.
In both Examples, we will NOT evaluate the second binding (assigning `m2` to `(div-safe 20 b)`). The `let-maybe` exits as soon as it encounters a `(result :Err)`

When using `let-maybe`, while you are on the "happy path" of the bindings and the main body of the progn your code can be assured that no error was encountered.


`let-maybe` has only one `:Err` escape for all of its bindings. If you need more, consider using `or-else` around an individual assignment. See below.

##### compare to `let`

Below we use `let` instead of `let-maybe`.  Note that this will NOT compile. This is because, unlike `let-maybe`, 
the regular `let` doesn't guard and unwrap the maybe values.
The `#'+` operator only accepts numbers, it does not accept `maybe` types, and thus the expression `(+ m1 m2)` fails.

Note that if we want to use `let`, we can by leveraging the `or-else` construct (see below) which safely
guard and unwrap a single `maybe` type. 


```
; this won't compile

;; -- math-3 --
(def-function math-3 (a b)
  (declare #(long long => (maybe long)))
 (let ((m1 (div-safe 10 a))
       (m2 (div-safe 20 b)))
    (+ m1 m2)))
```



#### a note about thread divergence

In the examples above (`div-safe, math1, math-2`) there are divergences being introduced into the flow of the kernel execution.

Remember that GPU kernel code is executed simultaneously by tens or even hundreds of threads sharing a single program counter. 
If any thread or group of threads needs to branch off onto a path that the others aren't taking, it results in a stall where some threads are 
simply waiting while the others finish that operation. 

Note first the explicit divergence in `div-safe`.   It  branches with `if` and then both branches return a `result`.  This
is a good example, because the branch is short and resolves again quickly.  Take care that when returning `maybe` values
that you don't introduce long branches, because if even one thread diverges, the entire warp stalls and waits.
Division by zero is not safe, so the use of `if` is mandatory. But consider using `select-if` in some cases. It
keeps threads synchronized (even though it fully calculates both consequent and alternate expressions). 


The second divergence is an implicit one. In both `math-1` and `math-2`, if a `(result :Err)` is encountered, then
that thread ceases executing the remainder of the function. It will wait until the other threads finish and then
they continue together. But note that while it is true that threads that encounter errors stall, they are NOT performing
extra work, nor are many different branches spider webbing away from the point of error. Instead the use of `maybe`
and `let-maybe` result in the minimal amount of stall and divergence. 



##### multiple return values

`maybe` and `result` support multiple return values. For example:  `(maybe int myVecType)`  `(result :OK someInt someVec)`


#### Guard: or-else 📝

`or-else` is a macro that takes a maybe and returns either 
its success value(s) or some other value(s) of the same type.

This is very useful for guaranteeing that even in the face of errors
that a function can consistently operate with SOMETHING and is not
forced to return 'maybe' simply because one of its sub-functions uses it.
 It does not prevent the `maybe` from being logged. 

```
;; -- some-math-ops --
(def-function some-math-ops (a b)
  (declare #'(float float => float))
  (let ((m (or-else (div-safe a b) 1))  ;<-- if there is an :Err, m will be '1'
        (n (+ a b)))
     (* m n)))
```


Type Functions and Constraints.
-------------------------------

Crisp has support for built-in type functions ( `is-numeric?` `is-integer?` etc) and
constraining templates with them.  But the ability for user define type constraint functions is
not yet realized.


### def-constraint 📝

Constraint functions are not regular functions. They are limited to where they can
be invoked and must be fully evaluable at compile time. All constraint functions 
have the same signature and do not need to declare it. Every constraint function
takes a single type as an argument and returns a boolean. 

They cannot perform other actions, like generating specializations or defining new types etc.
If it is C++ SFINAE-like support you seek, check out `defmacro` and the
section on "Conditional Compilation". 

Example:

```
(def-constraint has-energy? (T)
  (type-has-prop? T 'energy))


(def-constraint is-comparable? (T)
  (and (has-overload? #'< #(T T => bool))
       (has-overload? #'> #(T T => bool))))
```

Constraint functions are primarily used in conjuction with `with-template-type`.  
See the sub-section on "type constraints" above.

Crisp has some functions that can help you define your own type constraints:

#### type-has-prop?

`(type-has-prop? someType propName)`

evaluates to T/nil if something of someType has a member with that name, accessible
with `(<propName>~ obj)`
e.g.  `(type-has-prop? T 'length)` 


#### has-overload?

`(has-overload? someF someSignature)`

evaluates to T/nil if a particular function has an overload of the provided signature.

e.g. `(has-overload? #'+ #(float float => float))`

#### is-substitutable-for?

`(is-substitutable-for? substT baseT)`

The `is-XXXX?` types constraint functions are exact. If using derived types, 
flexibility might be desired. `is-substitutable-for?` returns True if the type `substT` 
can be substituted for the type `baseT`. The substitution follows the `:subst` key 
when derived types are used.

```
(def-struct point ...)
(def-derived-type coordinate point :subst :pass-derived)

(is-substitutable-for? coordinate point) ;  => True ( because :pass-derived)
(is-substitutable-for? point coordinate) ;  => False.
```

| `:subst`        | `(is-substitutable-for? derived-T original-T)` | `(is-substitutable-for? original-T derived-T)` |
|-----------------|------------------------------------------------|------------------------------------------------|
| `:no`           |  `nil`                                         | `nil`                                          |
| `:equal`        |  `T`                                           | `T`                                            |
| `:pass-derived` |  `T`                                           | `nil`                                          |
| `:pass-orig`    |  `nil`                                         | `T`                                            |



Continuation Kernels
--------------------



### Continuation Kernels 📝

A common practice in GPU kernel coding is begin with with one kernel, that perhaps uses a certain
distribution of local and global work sizes, and then to complete that calculation with second kernel, 
that is typically enqueued with a set of local and global work sizes tailored to it. 

This occurs because there is no way to marshall which workgroups execute in which order, and there are
no "global barriers" with which to enforce it. Atomics can be used as ersatz barriers, but overuse often leads to unused GPU cFapacity and stalled threads. The "last man standing" strategy (see `when-is-last-workgroup`)
is an example of working around these limitations. 

When an algorithm has clearly defined stages, and those stages might benefit from a separate enqueue, then 
Crisp has two choices: `def-orchestration` and "continuation kernels". 

`def-orchestration` is simple to use and lets you easily configure hoisting code for launching
kernels sequentially and moving data between them, or launching them isolated in parallel, or even
doing data interleaving with overlapping kernel-invocation/memory-copies. See the [Hoisting and def-orchestration](#hoisting-and-def-orchestration) section for more.

While `def-orchestration` provides a general framework for sequencing kernels, continuation kernels 
offer a unique advantage in specific scenarios: compile-time capture.  This superpower allows
 a macro using `let-kernel` to capture a function arg at compile time, which means
that BOTH kernel stages can use some same common worker function without having to "pass" that across the
host-device barrier. 

#### `let-kernel` 📝

`let-kernel` is a binding special form similar to `labels` in Common Lisp. It defines a new kernel
function.  You can invoke that kernel in the "last place" of some other kernel.  No operations should
be performed AFTER a continuation kernel is invoked. The compiler will warn you if you do.

`let-kernel` can be used anywhere a `let` binding could, but its primary and safest use is for 
defining a continuation kernel inside a `def-kernel`.  To ensure a clear execution model, the 
compiler requires that the declarative invocation of the continuation kernel must be the **final expression**
in its scope.  A warning will be issued if any code follows this invocation. 
This is typicallly done with `launch-kernel` (see below).

The launch-kernel directive used to specify the continuation is not executed by the initial kernel; it compiles to a NOP. Its purpose is purely declarative: it signals to the hoisting code generator which kernel to launch next.  
The hoisting code that the Crisp generates will demonstrate loading and enqueueing the first kernel,
waiting on it complete, and then enqueing the second one, typically sharing memory args between them.

If using `let-kernel` it is a good practice to `declare` the desired local and global work sizes so the
hoisting code will be optimal.


#### Variable Capture
It is important to note that `let-kernel` does not create a lexical closure. Any variables from the 
surrounding scope that are used inside the `let-kernel` body must have their values known at compile time. 
This allows the compiler to "bake in" or inline these values (such as a constant identity value or a known `#'someFunction`) directly into the new kernel's definition.

If a value is only known at runtime (for example, a variable passed as an argument to the outer kernel), 
it cannot be captured. Instead, it must be passed as an explicit argument to the continuation kernel itself.


##### `kernel-name` 📝

`(declare (kernel-name "some_name"))` 

The `let-kernel` binding will determine the name of the kernel that is generated. But if you need to
name it relative to some other function argument, `declare` a `kernel-name`.  

If this declaration is missing, the kernel will take the name of the binding itself. 

Regardless of the method, remember that kernel names have to obey C identifier naming rules.

##### `launch-kernel` 📝

`(launch-kenrnel (continue-later A C ) :copyback (A C))`

It is not possible to invoke any kernel function from any other. But `launch-kernel` CAN 
appear in your code with a kernel invocation.  It should appear as the **final expression**
of your kernel execution.

The compiler will simply NOP out the actual `launch-kernel` invocation from the calling kernel.
It does nothing and doesn't effect the compilation of the kernel in which it appears.

But the hoisting code that is generated WILL respect it, and will hoist that target invocation
after your own kernel.

It supports an optional `:copyback` key which can be used to list the arguments that should be 
copied back to the host when the continuation kernel is done. Only paramters to the continuation 
kernel itself OR the original kernel can be named in the copyback list. 

example
```
; define two kernels, one launches the other.
(def-kernel something-else (V) ...)

(def-kernel first-this (A B &out C))
   ... ;; do something
   (launch-kernel (something-else C)))
```

`launch-kernel` is also how "continuation kernel" invocations are specified
and realized. Additionally, it can appear in a `def-orchestration` context (see below).


#### Continuation Kernel Example

```
;; -- two_stage_operation --
(def-kernel two_stage_operation (A B C)
    (declare #(my-v-t my-v-t my-v-t => nil)
             (local-size :derive-from B :msg "two_stage_operation local work size should be the same as the length of B")
             (global-size :set-to (+ (length~ A) (length~ B) (length~ C)) :msg "two_stage_operation global work size
             should be big enough for all three vector arguments"))
    (let-kernel ((continue-later (a &out c)
                  (declare (kernel-name "last_stage_op")
                          #(my-v-t my-v-t => nil)
                          (local-size :derive-from A :msg "last_stage_op requires a local work size at least as long as A")
                          (global-size :derive-from C :msg  "be sure to set global workd size big enough to accomodate C"))
                    ;; perform operations in continuation kernel
                      ... ))
        ;; do operations for first stage
        ...
        ;; this isn't a real invocation.  It just demonstrates to the hoisting code
        ;; HOW this function expects the continuation kernel to be called
        (launch-kernel (continue-later A C) :copyback (B C))))
```


`declare` forms
---------------

These are `declare` forms that are planned for the future.


| Name          | Example                     | Fun | Let | Description |
|---------------|-----------------------------|-----| ----|-------------|
| `type-signature-of` | `(type-signature-of #'addInts)` | Yes | No | 📝 reuse type signature of another function as own | 
| `use`         | `(use +image-mask+)`        | Yes | Yes | 📝 the context requires some constant storage vector / tensor |
| `not-inline`      | `(not-inline)`                  | Yes | No  | 📝 asks that the compiler NOT inline this function. |
| `inline`      | `(inline)`                  | Yes | No  | 📝 asks that the compiler inline this function. |




#### kernel-name 📝
`(declare (kernel-name "some_name_${T}"))`
Used in `let-kernel` to name a continuation kernel.  See [Continuation Kernels](#continuation-kernels)

#### single-task 📝
`(declare (single-task))`

Communicates back to the hoisting code that this kernel should be run on only one thread. Used in `def-kernel`

#### entrypoint 📝
`(declare (entrypoint))`

For library writers. See the [entrypoint](#entrypoint-1) section


#### warp-convergent / workgroup-convergent. 📝
For authors using `defmacro`. 
Tells the compiler this progn CANNOT be called in a divergent branch. See [the dedicated section](#declare-warp-convergent-and-declare-workgroup-convergent) on this topic.



#### (constexpr <varName>) 📝
`(declare (constexpr someVar))`

The compiler will check that `someVar` is compile-time calculable, and emit an error if it is not.

NOTE: this one is likely to be dropped.



### Single Task 📝

A single task kernel is a kernel that runs on exactly one thread. While it is simple to understand be warned that it is not
necessarily performant. If you have only one single task kernel running, the majority of your GPU power idles untapped. 
When scheduling a single task kernel, look for opportunities to run it while other work is being done.

`single-task` 
Put the symbol `single-task` into the `(declare ...)` of the kernel. When it sees this, the compiler will surround
the main body of the kernel with a check to ensure it is run by only one thread.  And the hoisting code that
is generated will set the global work size (thread count) to be 1.  

```
;; -- do_little --
(def-kernel do_little (#| some args |#)
  (declare single-task)
  #| some work |#
)
```

```
// example OpenCL hoisting code
 clEnqueeuNDRangeKernel( someCommandQueue, doLittleKernel, 
                          1 /* work_dim */,
                          0 /* global_work_offset */,
                          1 /* global_work_size -- just ONE thread */,
                          1 /* local_work_size */,
                          eventCount, waitList, &someEvent); 

```
<!-- NOTE: what might be a better "real" example for single-task? -->


The following are under consideration and have yet to be fully defined:

- inline
- not-inline
- (critical varName 100)  // how critical is this to NOT spill. 100== never 0== ok sure.
  the problem here is that unless we have FULL control these are promises that can't
  be kept.  just use 'register' in the interim. 



kernel strategy declarations
----------------------------

In addition to `global-size`, `occupancy-target` and several others, the following declarations
may be coming to Crisp in the future. 

#### check-thread-bounds 📝
By itself, the `global-size` expressions above doesn't result in any change to the 
the way the kernel compiles or runs. It is mostly for communicating intent to the host which 
will be hoisting the kernel. But it DOES interoperate with the `check-thread-bounds` predicate.

```
(check-thread-bounds i)
(check-thread-bounds x y)
(check-thread-bounds x y z)
```
`check-thread-bounds` returns T if the provided index value(s) is less than the value specified by the `global_work_size` when the kernel was enqueued. This makes it very useful for bounds checking, especially if the `global_work_size` 
has been "rounded up" to a multiple of the workgroup size by the host.

```
;; -- lighten_image --
(def-kernel lighten_image (image-data width height)
   (declare (type image-data (vector uchar :address-space :global))
            (type width height ulong)
            (global-size :derive-from ( width height) :strategy :one-thread-per)) ; <-- this sets the upper bound for check-thread-bounds 
  (let ((image-matrix (make-tensor image-data width height)))
    (in-each-thread (x y)
      (when (check-thread-bounds x y) 
        (inc! (~ matrix x y) 30)))))

```

#### check-wg-bounds 📝
Like `check-thread-bounds` but influenced by the `local_work_size` enqueue value and meant to be used on workgroup indeces.

#### declaring local-size / global-size in sub functions.
The declarations of the local or global size preference is optional, though highly recommended. It can be done
in the scope of a `def-kernel` or in the scope of a `def-function`.  The compiler will look at the call chain for any kernel to see what values it should request in the hoisting code for global and local sizes.  
If there are competing declarations in the kernel and different sub functions then the compiler will emit a warning informing you. When there are conflicts the hoisting code will recommend that the GREATEST of the competing sizes
be used. 


#### check-async-hazards 📝

If present, the scope is checked to see if there is illegal access of memory between an async `(request-)` and the matching `(await-request )`
A compile error is emitted if forbidden access is detected.






when-is ...  macros
-------------------

Crisp 1.0 has `when-thread-is` and other similar macros. But there are some variants that are speculative and have been deferred.

### when-is-last-warp / when-is-last-thread 📝
```
(when-is-last-warp (lane-id) ...)
(when-is-last-thread (local-id) ...) ; <-- available in 0,1,2,3 arity
```
That "last man standing" pattern is also availabe for the last warp in a workgroup,
or the last thread in a workgroup. These use a local `atomic-dec!` so they have less
stall. See `when-is-last-workgroup` for an explanation. 

For the last thread or warp in the last workgroup, simply compose the two constructs:
```
(when-is-last-workgroup ()
  (when-is-last-thread ()
   ...))
```




Low Level Routines (Bit packing)
---------------------------------

## Hardware Bit Packing / Unpacking 📝

Modern GPU hardware has built-in intrinsic functions which can quickly pack and unpack values out
of bitfields, sometimes with a loss of accuracy. If you expect to read or store these values
from a vector or tensor exactly once then the best practice would be use Crisp derived types and 
custom getter/setter functions. See the example for `op-pack-11` below.

### `op-pack-11` / `op-unpack-11` 📝
Take three floats and store them in 32 bits by converting two of them to 11 bit floats and the third
to a 10 bit float.  Unpacking them to normal 4-byte floats for operations

```
(op-pack-11 float-1 float-2 float-3) => uint
(op-unpack-11 uint) => float-1 float-2 float-3
```

#### Best Practice

Rather than passing a vector of `uint` around, use `def-derived-type` to
define your own type and do the packing in the setters and getters.

```
(def-derived-type my-HSL-vec (vector uint :align :compact) :subst :no)

(def-function ~ (vec index)
   (declare #'(my-HSL-vec uint => float float float))
   (op-unpack-11 (~ vec index)))


(def-setter ~ (vec index f1 f2 f3)
   (declare #'(my-HSL-vec uint float float float => nil))
   (set! (~ vec index) (op-pack-11 f1 f2 f3))))


(def-kernel distort (hsl-scene)
  (declare (type hsl-scene my-HSL-vec))
  (loop-vector-stride hsl-scene (i)
    (let ((hue sat light (~ hsl-scene i)))
      ;; note - can someone tell me what this does? I bet it's not good.
      ;; but, hey, it's coalesced access. So who cares? 
      (inc! hue .3)
      (dec! sat .2)
      (inc! light .1)
      (set! (~ hsl-scene i) hue sat light))))
```

### `op-pack-half-2x16` / `op-unpack-half-2x16` 📝

```
(op-pack-half-2x16 float float) => uint
(op-unpack-half-2x16 uint) => float float
```
- What it does: Packs two 32-bit floats into two 16-bit floats (half precision) inside a single `uint`.
- Use case: Storing UV coordinates, normals, or colors where 32-bit precision is overkill but 8-bit is too low. This is probably the most widely used packing op after 8-bit color.

Obviously, if you are using `half` you don't need this, you can just bit-shift and cast.

### `op-pack-unorm-4x8` / `op-unpack-unorm-4x8` 📝
```
(op-pack-unorm-4x8 float float float float) => uint
(op-unpack-unorm-4x8 uint) => float float float float
```
- What it does: Packs four 32-bit floats (clamped to 0.0-1.0 range) into four 8-bit unsigned integers inside a single `uint`.
- Use case: Standard RGBA8 color data. This handles the float-to-int conversion and packing in one fast hardware instruction.

### `op-pack-snorm-4x8` / `op-unpack-snorm-4x8` 📝
```
(op-pack-snorm-4x8 float float float float) => uint
(op-unpack-snorm-4x8 uint) => float float float float
```
- What it does: Same as above, but for SIGNED normalized values (-1.0 to 1.0).
- Use case: Storing normals (nx, ny, nz) or vectors in 8-bit precision.

### `op-pack-unorm-2x16` / `op-unpack-unorm-2x16` 📝
```
(op-pack-unorm-2x16 float float) => uint
(op-unpack-unorm-2x16 uint) => float float
```
- What it does: Takes two 32-bit floats (0.0-1.0), converts them to 16-bit unsigned integers, and packs them into one 32 bit `uint`
- Use case: High-precision texture coordinates or depth values.

### `op-pack-double-2x32` / `op-unpack-double-2x32` 📝
```
(op-pack-double-2x32 uint uint) => double
(op-unpack-double-2x32 double) => uint uint
```
- What it does: Packs two 32-bit unsigned integers into a single 64-bit double.
- Use case: Mostly for passing 64-bit data through pipelines that might be restricted to 32-bit registers, or bit-casting.

<!--

These are used fairly common in shaders, but there is usually no hardware level unpacker for them.

Plus, the "shared exponent" thing makes them more akin to the microfloat-blocks.  

If we wanted to provide unpacking, we'd have to do it ourselves, likely with no hardware acceleration.

For that reason, I'm keeping this out of the spec until later.

### `op-pack-rgb-9e5` (Shared Exponent)  Pack only.
- What it does: Packs three floats into a 32-bit integer using a shared 5-bit exponent for all three channels.
- Use case: HDR lighting/color. It has no sign bit (positive only) but handles large dynamic ranges better than standard fixed-point. It is often an alternative to the `11-11-10` format of `op-pack-11`


-->


Branching: select-if
-----------------------

Deferred from 1.0.  Speculative

### Predicated Selection 📝

Because the cost of branch divergence is so high, it is often just preferable to evaluate BOTH the consequent and alternative and
select the correct one in response to a predicate. That what `select-if` is for. Use it with simple values for `<expr-A>` and `<expr-B>` 
and you'll be fine. 

`(let ((v (select-if <predicate-expr> <expr-A> <expr-B>))))  ; BOTH expr-A and expr-B will be evaluated/executed. `

This does NOT have shortcut evaluation like in C++.  Recommend that `<expr-A>` and `<expr-B>` be simple.

There is no uniform `+` or `*` variant for `select-if`.



Higher Order Functions
----------------------


### Lambda No, Curry Yes 📝
Because the GPU has only one callstack per warp (not one per thread), lambda functions are 
not supported. This is because they enable lexical closures (capturing variables from their surrounding scope),
 which would add significant complexity to the kernel's memory model and is 
 difficult to map efficiently to GPU hardware.  
The Common Lisp `labels` macro is similarly not supported for this same reason.

#### `curry` 📝

```
(curry #'someFunction <uniform-arg0> ...)
```

But a limited form of "currying" IS available.  
The `curry` form takes a function of N arguments as its first arg, followed by M uniform args where 
M <= N. It returns a new function that accepts (N-M) arguments and can be passed to other HOF functions.

By "uniform" we mean that the argument binding values that are accepted by the `curry` form MUST
be uniform across the entire workgroup.  Thus, they either must originate in the kernel parameter list,
be declared `uniform`, forced to be uniform with `to-uniform`, etc. If crossing function calls, the compiler
will check up through the call chain to make sure that it can verify that these captures to `curry` are, in fact,
uniform. This particular compiler check will 
be deferred for library functions marked as `entrypoint` BUT the requirement remains and will be enforced
when the call-chain ends up underneath a kernel.  This requirement is so capturing them doesn't introduce divergence or the complexities of capturing thread-local state

The example in the next section shows `curry` in action.

<!--
Implementation Notes
for transpilation, create a new uniquely named inline C function that takes each capture as an arg, PLUS the expected arg
and use that instead of original 
-->

#### `compose` 📝

```
(compose #'secondFunction #'firstFunction) => #'combinedFunction
```

`compose` combines to functions. For `firstFunction` whose type is `#'(T => U)` 
and `secondFunction` whose type is `#'(U => Z)`  a new function is returned that 
performs both, first calling  `firstFunction`, then followed by `secondFunction` on its output. It's type is `#'(T => Z)`.
In C++ parlance the resulting function performs `secondFunction(firstFunction(x))` . 


In the example below, we wish to use the `filter` function which takes a predicate that maps `T` to `bool`.  (ie  `#'(T => bool)` )
But we want to use `lookup`, which takes TWO arguments, not one.   We can use the `curry` form
to create a new function `lookup-ref` .  But we want to filter if the reference is even,
so we use `compose` to combine the lookup with the check for even number.

```
(def-function lookup (someVec i)
   (~ someVec i))

(def-kernel cross_table (inputVec referenceVec &out outputVec matchCount)
  (declare #'((in-vec long) (in-vec long) &out (out-vec long) (cell ulong) => nil))
  (let ((lookup-ref (curry #'lookup referenceVec))
        (lookup-even? (compose #'is-even? lookup-ref))
        (count (filter inputVec lookup-even? outputVec)))
    (set-result! matchCount count)))


```

#### `ident` 📝

```
(ident x) => f where f(anything) => x
```

Given a value `x`, the `ident` function returns another function that, given any value
returns the original `x`. 

Note: This obeys the Compile Time Resolution rule. The compiler treats `(ident x)` 
not as a dynamic function pointer, but as a direct reference to the variable `x` 
inside the target scope. It is fully inlined and zero-overhead.


GPU BULITINS
-------------

Deferred from 1.0 release. Likely going to be dropped. 

| `get-global-id-abs` | `ulong3` | Absolute thread index: `get-global-id` + `get-global-offset`. |
| `get-global-id-abs n` | `ulong` | Scalar absolute thread index for compile-time dimension `n`. |
| `get-global-offset` | `ulong3` | The starting offset of the grid in 3 dimensions. |
| `get-global-offset n` | `ulong` | Scalar global offset for compile-time dimension `n`. |

`abs-when-thread-is` goes with them (deferred in endeavour 227): the same interface as `when-thread-is`, but
electing by the ABSOLUTE thread id, offset included.  Without a global offset the two are the same form.

A global offset exists only on SPIR-V / Level Zero (`zeKernelSetGlobalOffsetExp`; CUDA has none), and Crisp's
host code never sets one.  If this is ever revived, settle the semantics first -- three places disagreed
when 227 looked (2026-12-23):

- ideal_001 says `get-global-id` "always starts at 0" (relative);
- the codegen lowers it to SPIR-V `GlobalInvocationId`, which under OpenCL semantics INCLUDES the offset,
  and synthesises `get-global-id-abs` as `GlobalInvocationId + GlobalOffset` -- the offset twice;
- 193's `when-thread-is` subtracted the offset from `get-global-id` (227 removed that).

The builtins are still compiled (087/08 pins `get-global-id-abs`), but undocumented in the 1.0 spec.



`defmacro` helpers
-------------------


### target-has / device-has 📝

#### `(target-has <prop> &optional might:bool)`
`(target-has :fp64 T)`

`target-has` is a compile time ONLY macro that accepts a single keyword symbol for some
property. If the current compilation target definitively supports that property, it is T. 
If the compilation target definitively does NOT support it, it is nil.  But if the compilation
target is flexible (like SPIR-V) where it might or might not be supported,  then if the third
`might` argument is provided it evalutes to that.  In that case, were `might` not provided, it would be a compilation error.

#### `(device-has :fp64)`

`device-has` acts like `target-has` at compile time. If the target definitively supports
the capability (or not) then the expression evalutes similarly.  But in the event the
answer is not definitive at compile time, then the expression is replace by a runtime check.
At runtime it will detect the property and evaluate accordingly. 

In the event that some future exotic feature is neither compile time nor runtime determinable, the compiler
will error. 

```
Implementation Notes: for SPIR-V, device-has will require specialization constants, which means
coordination with the hoisting code.
```



#### `target-has` in `#+` / `#-`

Once `target-has` exists, it is the natural test for conditional compilation:
`#+(target-has :fp64)` beside the parameter tests of endeavour 230 (see Conditional Compilation).
Before 230 the form was a reader error ("unknown operator in feature expression"), and the design
doc's example of it is now written with a `def-parameter` instead.

#### `get-struct-members` ⚠️

`(get-struct-members 'point) => '(x y)`

This is a low-level introspection macro useful for writing other macros (such as `with-struct-accessors`)
For some named struct type it returns a list of property name symbols. 

Example (Reminder: this is all compile-time evaluated code from a macro, not runtime code in any Crisp top level execution context)
```
(let ((member-count (length (get-struct-members 'my-struct))))
  ...)
;; OR
(when (member 'energy (get-struct-members 'particle-struct))
  ...)
```

#### `get-struct-types` ⚠️

`(get-struct-types 'point) => '(float float)`

Another low-level introspection macro. For the named struct it returns a list of type expressions.

#### `get-c-t-length` 📝

`(get-c-t-length <vector-or-tensor-type>) => length or nil`

`get-c-t-length` is passed a vector type and will return its length if it is known at compile time.
Otherwise it returns nil.  Can be used for various purposes, including making unrolling decisions.



#### `get-current-context` 📝

`(get-curret-context) => :dispatch / :grid / :thread`

Returns the context at the place where the macro is called. Useful if you need to write macros
that alter behavior based on context in order to provide a predictable experience for the caller.


#### `is-thread-level?` 📝

`(is-thread-level? function-identifier) => T/nil`

`is-thread-level?` is a compile time introspection function that can help write certain types of macros.  It returns
`T` if the function in question was defined with `def-function` and `nil` for anything else.

Usage Example
```
(defmacro process-vector (vec func)
  ;; Check if 'func' is a simple, thread-level function
  (if (is-thread-level? func)
      ;; If YES: Wrap it in a grid-level primitive
      `(map-stride ,func ,vec ,vec)
      
      ;; If NO: It must be a def-grid-function, so just call it
      `(,func ,vec)))
```

#### `get-return-type` 📝

`(get-return-type function-identifier) => <Type>`

`get-return-type` is a compile time introspection function for macro writing. It returns the return type of the 
function in question. This is NOT the same as `return-type-of` which is a type expression meant to be used in 
a type declaration.  

Remember that Crisp types are NOT available at runtime. 

Example
```
(defmacro some-HOF-op (func A B &out C)
  ;; do some compile time checking
  (let ((ResultType (get-return-type func)))
    ;; 4. Check if the output vector 'C' matches.
    (c-t-assert (type-equal (element-type C) ResultType) "Output vector C has wrong type")
    ...
```

#### `get-signature` 📝

`(get-signature function-identifier)` => <Signature>`

```
(get-signature #'int_vector_sum) =>  `((vector int :align :compact  :address-space :global) &out (vector int :align :compact  :address-space :global))
```


#### `can-call?` 📝

`(can-call? function-identifier &rest argument-types) => T/nil`

`can-call?` is another compile time introspection construct for macro writers. With it you 
can determine if some function is "callable" with some set of argument types. 

Example:
```
(can-call? #'+ 'int 'float) =>  T 

(can-call? #'* 'int 'point) => nil
```

## `entrypoint` 📝
```
(def-grid-function foo (...)
  (declare (entrypoint))
   ...)
```

`entrypoint` is a declaration that can appear in any non-kernel function. It is similar to `DllExport`, in that it
tells the compiler that function is a top-level API function that should not be optimized away.
Further `entrypoint` functions are compiled "library-wise", meaning the function and all its dependencies get
bundled together (typically in a .bc file). This results in fast compilation for any kernel that uses it.


Static Analysis
---------------



### check-coalesce 📝

```
;; in a kernel or function progn:
(declare (check-coalesce))  

;; top level of a file.
(declaim (check-coalesce #'some-function))
```

Coalesced memory access is faster than just random memory access. But it requires
- warp-level operation: access to be performed by threads in a single warp
- uniform: all threads execute the same load or the same store instruction at the same time
- contiguous and linear access - the threads' memory addresses should be adjacent and follow
  the same order as the thread id.

The compiler can check for this.  If you put a `check-coalesce` in a kernel or functions `declare` block,
or specify the kernel/function in a top level `declaim`, then this check will be performed
and a warning emitted if the function in question is not using coalesced access and a note if it is ok.


### check-bank-conflicts 📝

```
;; in a kernel or function progn:
(declare (check-bank-conflicts))

;; top level of file
(declaim (check-bank-conflicts #'some-function))
```

Local/shared memory is divided into a number of parallel memory banks (typically 32). 
Performance is highest when threads in a warp access different banks. If multiple threads
in a warp access the same bank simultaneously, it's a bank conflict, and the
accesses are serialized, killing performance.

When this check is enabled, the compiler analyzes all access to `:local` vectors. 
It looks at the index calculation for each thread within a warp. If it can prove that multiple
threads are accessing memory with a stride that is a multiple of the bank count 
(e.g., thread i accesses local_array[i * 32]), it issues a warning.  It will emit a note if it 
the analysis completes and no conflicts are found.


### check-divergence 📝

```
;; in a kernel or function progn:
(declare (check-divergence))

;; top level of file
(declaim (check-divergence #'some-function #'other-function))
```

While some divergence is unavoidable, sometimes you may write a function that you believe
should be completely uniform for all threads in a warp.

BUT, it is easy to overlook that some Crisp macros (for example, 'when-thread-id-is`) or
other behaviors may introduce divergence.

This check looks specifically for warp level divergence.
When this check is enabled,  the compiler analyzes all conditional branches (if, cond) inside the function. 
If it finds any branch whose condition is not a uniform value 
(i.e., the condition depends on something like get_lane_id or a non-uniform memory load), 
it will emit a warning.  It will emit a congratulatory note if it is ok.

<!-- NOTE
(declare (convergent)) can be used to declare a block as non-diverging, which will trip this error.
We use that declaration on potentially deadlocking calls.

reduce-to-warp  has it now.  Very important that reduce-to-warp is called by ALL the threads
in the warp, not just some.  

-->



## Deferred: cluster-scale topology (`def-topology` / `def-orchestration`)

Everything above targets **one** GPU.  A larger design — `def-topology` describing a multi-device
mesh or fabric, `def-orchestration` placing data across it with `:distribution` / `:location`, and
cross-device transfers over a `:p2p` / `:pcie` / `:pgas-fabric` barrier — is **set aside for now**
and lives in [`topology.md`](topology.md).  It remains the intended direction for multi-GPU,
cluster and out-of-core work.

Nothing above depends on it.  The single-GPU MMA optimization arcs stand on their own, and
`make-async-barrier` no longer takes the cross-device `:type` key that design assumed.


## Hoisting and `def-orchestration` ⚠️

When compiling, you can elect to have the Crisp compiler output "hoisting" example code. 
This is example code in C++ or Python that demonstrates how to read in the binary file,
create a program object, get a kernel, allocate memory, enqueue memory, set kernel arguments,
enqueue and run the kernel, and retrieve any result data (`&out`) after. It is entirely
optional, but can be a useful feature for debugging or sanity checking.

By default every kernel defined in the .crisp files (or instance of `gen-KERNELNAME` if templated) will 
have this hoisting code output for it when generating hoisting code.

But oftentimes kernels aren't intended to be run in isolation. They are intended to be run in conjunction
with other kernels. `def-orchestration` is Crisp affordance for this, it lets you communicate in a 
simple fashion how one kernel is expected to run relative another. And with this information
Crisp can both generate better hoisting code for you AND perform evaluations of your kernels at compile-time
and warn or error if compatibility or use issues are detected.

### `def-orchestration` 📝

`def-orchestration` has the basic syntax of a function. It has an argument list (often empty), a let block where variables can be bound to kernels or memory, and then it invokes those kernels with a `launch-XXXX` form and a "launch directive" (which looks like a regular function call `(<kernel-var> <mem-var0> ...)` ).

The arg list for `def-orchestration` supports `&key` arguments ONLY. Every argument to a `def-orchestration` MUST be a keyed argument. Positional args are not supported, neither are `&optional` or `&out` or `&rest`.   These arguments are provided when invoking `gen-XXXX` on the orchestration and must be compile-time known. 


`def-orchestration` CAN be templated.

If a `def-orchestration` is not templated and has no arguments, then it will be considered a "immediately realizable" orchestration, and then outputting hoisting code, the Crisp compiler will output a hoisting file for it (ie a .cpp, .cu or .py file). One file per orchestration.  Similarly, if there are multiple kernels referenced by the orchestration then the IR output (.spv or .ptx) will contain all of them. One .spv/.ptx/.ll file per orchestration.

However, if a `def-orchestration` is templated, or has arguments it will NOT be considered a "immediately realizable" orchestration and nothing will be generated for it, itself. In this case you must use place a  `gen-XXXX` form on the orchestration at the top level of a .crisp file to specialize it. Each invocation of `gen-XXXX` will result in outputting a single IR file (.spv/.ptx/.ll) and a single hoisting example file (.cpp/.cu/.py).  For example:

```
(with-template-type (T)
  (def-orchestration fancy-kernel-dance (&key node-count)
      (let ((K (gen-dance_kernel T))
             (topo (workstation-topology node-count))
            ...))))

;; gen- the orchestration
(gen-fancy-kernel-dance float :node-count 16)
;; and another!
(gen-fancy-kernel-dance long :node-count 1)
```

Using topologies is "advanced" and entirely optional. It is covered in `topology.md`     


Let's dive into some simple examples.

#### "default" orchestration ✅

```
;; assume vector_add is defined and is not templated, uses &out
;; (vector_add A B &out C)

;; -- just-vector_add --
(def-orchestration just-vector_add ()
  (let ((K (gen-vector_add))
        (A (allocate-tensor K::A))
        (B (allocate-tensor K::B))
        (C (allocate-tensor K::C)))
  (launch-sequential (K A B C))
  (copy-back C)))
```
The above is equivalent to the default orchestration Crisp would produce when hoisting
`vector_add`, if none wer provided.  It "generates" the kernel, prepares memory for each vector, enqueues it, and copies
back to the host any `&out` data.

This introductory example shows the `def-orchestration` begins with a name for the orchestration
and is followed by a series of command for how to launch kernels. 

Let's take a quick look at its pieces:

##### gen-KERNEL_NAME 📝

In the context of an orchestration you'll typically want a variable to refer to 
the kernels you intend to launch. Use `gen-KERNEL_NAME` for this. For kernels that are 
templated, this is also used to generate its type. Don't forget that in this case a
kernel name string will be required and it must obey the C language naming rules.
 `(gen-templated_kernel float "name_of_kernel")`

##### allocate-tensor and kernel_var_name::param-name 📝

`(allocate-tensor <VectorType> &key :shared <bool> :topology <topo> :location <loc> :distribution <dist>)`

For every vector argument to pass to a kernel, use `allocate-tensor` and Crisp will generate
the code to set that up when outputting the hoisting code. The `<VectorType>` should be a complete
vector type, BUT there shortcut that let's you just grab the type directly from the kernel definition:

`kernel_var_name::param-name` Using the name of the kernel _variable_ that is in scope of the
`def-orchestration`, NOT the name of the kernel itself (ie `K` in the above, not `vector_add`) 

`:shared <bool>` : whether to allocate the tensor in shared memory. Defaults to false. For simple kernels with simple deployments and not aggressive memory requirements, using shared memory is vastly simpler. But it can be a performance liability if those things aren't true.

`:topology <topo>` : Only required for doing Out of Core operations or using multiple nodes.  See topology.md for mor information. 

`:location <loc>` : Not required unless doing Out of Core operations or using multiple nodes, see topology.md for more informaation.  Specifies where to allocate the tensor, either `:device` or `:host` or a topology specifier.

`:distribution <dist>` : Only required when using multiple nodes (PGAS), see topology.md for more information. 

##### allocate-cell 📝
```
(allocate-cell <VectorType>  &key :shared <bool> :topology <topo> :location <loc> :distribution <dist>)
(allocate-cell <Type>  &key :shared <bool> :topology <topo> :location <loc> :distribution <dist>)
```

`allocate-cell` will allocate a single cell. It can take a complete vector type, or a `vector-var-name::param-name` type shortcut , or just a type like `float` or `int`.

The `:shared`, `:location`, and `:distribution` keywords are the same as in `allocate-tensor` above.


##### copy-back 📝
```
(copy-back <hoist-vector-var>)
```

For any data you expect to be modified on the GPU, if you want it copied back 
to the host use `copy-back`. Crisp will generate code for that in the hoisting example.




#### kernel template instantiation

```
;; assume both vector_add and vector_sum are templated for some element-type.
;; (vector_add A B &out C)
;; (vector_sum DATA-IN &out RESULT)

;; -- add-and-sum-doubles --
(def-orchestration add-and-sum-doubles ()
  (let ((VADD (gen-vector_add double "v_add_double"))
        (VSUM (gen-vector_sum double "v_sum_double"))
        (A (allocate-tensor VADD::A))
        (B (allocate-tensor VADD::B))
        (C (allocate-tensor VADD::C))
        (RESULT (allocate-cell VSUM::RESULT)))
  (launch-sequential
     (VADD A B C)
     (VSUM C RESULT))
  (copy-back RESULT)))

; this orchestration will cause the kernels `v_a_double` and `v_s_double` to be created in the output.
```

Recall that when a kernel is templated, `gen-KernelName` is used to specialize it and a kernel name string is required.
Here, that is leveraged. Note that this orchestration is effecting the compilation. It is generating
two kernels ( `v_a_double` and `v_s_double` ) that will appear in the output.

#### template def-orchestration 📝

`def-orchestration` can itself be templated. Within its body `${XXXX}` can appear in strings and 
evaluate to the name of the type `XXXX`.

```
(with-template-type (T)

  ;; -- add-and-sum-any --
  (def-orchestration add-and-sum-any ()
    (let ((VADD (gen-vector_add double "v_add_${T}"))
          (VSUM (gen-vector_sum double "v_sum_${T}"))
       ...))))

(gen-add-and-sum-any float)  ; kernels `v_a_float` and `v_s_float` will be created in the binary.

```
`def-orchestration` can be templated. Like kernels, nothing will be generated by the compiler 
(not for regular output nor hoisting) UNLESS one or more `gen-Orchestration-Name` appear in the .crisp file.

This is a good way for Crisp libraries to provide orchestration code, since it is ignored otherwise. 
It is then incumbent on the user of the library to explicitly put the desired `gen-XXXX` form in
their own .crisp file.


#### `_` as a dummy var placeholder. 📝

The "calls" to a vector variable in an orchestration must have the correct number of arguments for that kernel.
But you don't have to be burdened to declare and bind each and every one. For any argument position
you can't be bothered to worry about, just use `_` and Crisp will look up what type that argument should be
and make a dummy var for you and pass it.  

`(launch-sequential (VADD _ _ _))`  <-- invoke the `vector_add` from the earlier examples with dummy
placeholders. Crisp will provide the right arg type, whatever that is (vectors in this case).

#### More notes on `def-orchestration`

Hopefully those examples give you a grounding on how it can be used. It is important to remember
that the forms inside the body of `def-orchestration` are used to just generate sample code and
ensure that certain specializations are instantiated. 

Because `def-orchestration` focuses on high-level data flow using Crisp's typed views, 
it is generally not used with kernels defined via `def-kernel-exact`, which operate at a lower level with raw argument types

The forms that can appear inside `def-orchestration` are quite limited. It is NOT a Crisp 
execution environment. 

Presently, the following forms are the ONLY ones allowed within the body of a `def-orchestration`:
- `launch-sequential`
- `launch-kernel`
- `launch-parallel`
- the `dotimes` and related `dec-` / `do-` macros
- `_`  
- `let`
- `kernel_var_name::param-name` identifier 
- `allocate-tensor`
- `allocate-cell`
- `allocate-massive-tensor` (see topology.md)
- `tile-from` (topology.md)

### launch-sequential 📝

```
(launch-sequential  &rest launch-specification)
```
`launch-sequential` takes a series of "launch-specifications" and the hoisting code that is
generated will enqueue them all and prepare a device-side event based synchronization.
The CPU is free to do other things while the sequence of kernels run, and it does not need to do participate during the sequence.

#### launch specification

A "launch specification" is simply a kernel _variable_ and the correct number of arguments. eg. `(VADD A B C)` or
`(VADD _ _ _)` or `(VADD _ B _)` etc

### launch-kernel 📝

```
(launch-kernel launch-specification &key :pipeline-stages <int>)
```
Launches exactly one kernel invocation. Multiple invocations mean serial enqueues.

Multiple `launch-kernel` invocations are NOT the same as `launch-sequential`, because `launch-kernel` invocations return to the host after each kernel operation completes, but  `launch-sequential` does not.

The `:pipeline-stages` keyword is advanced. See "Out of Core Orchestration" in `topology.md` 

```
(launch-kernel (VADD A B C))
(launch-kernel (VSUM C RES))
(copy-back RES)
```

### launch-parallel 📝

```
(launch-parallel &rest launch-specification)
```

`launch-parallel` is much like `launch-sequential` except that the kernels are all launched parallel to one
another. Crisp will add code to divide the available thread space up between them (excepting `single-task` kernels which just get one thread). Exactly how this is done is target implementation specific. It could use individual queues.

Note the parallel kernels can't safely write to the same vectors (whether marked with `&out` or not). Crisp will 
error if it detects parallel re-use of `&out` vectors, but even if you sneak around the compiler it still won't
work correctly.



Crisp: Deferred Cluster-Scale Topology
--------------------------------------

> **⚠ DEFERRED.**  Everything in this document is set aside.  It describes an earlier, larger
> design in which a Crisp kernel could be compiled for a cluster — a torus mesh, a fat-tree
> superpod — as readily as for one GPU, with `def-topology` describing the machine and
> `def-orchestration` placing data across it.  None of it is implemented.

The material that **did** ship — hardware profiles, async tile loading and its barriers,
clusters and DSMEM, synchronization, rings, warp specialization, and the matrix-multiply / MMA
forms with both vendor optimization arcs — now lives in the main design document under
**Topologically Aware Compilation** in [`ideal_001.md`](ideal_001.md).  Look there first; this
document is kept for the cluster-scale design that has not been built.

What remains here:

- **Topologies** — `def-topology`, `compute-unit`, `interconnect`, and the algorithmic metadata
  that would let the compiler reason about a fabric.
- **`def-orchestration`** — data distribution and residency across a topology.
- **Out of Core Orchestration** — progressively enqueuing data too large to fit on the device.
- **Primitives** — the raw movement / synchronization / signaling forms those would need.


Topologies
----------

> **⚠ DEFERRED (2026-07).**  `def-topology` / `def-orchestration` and everything in this section
> (multi-device meshes, fabrics, `:distribution` / `:location`) are **set aside for now** — the
> intended direction for multi-GPU / cluster / out-of-core work, but not on the current path.  The
> single-GPU MMA optimization arcs (see "Matrix Multiplication Optimization") do not depend on it,
> and `make-async-barrier` no longer takes a `:type` key.  Read this section as design intent, not
> current behavior.

- **Topological-Aware Compilation.**  Write a kernel once and retarget it from a single GPU to a torus mesh or a fat-tree supercomputer without touching the kernel code. `def-topology` and `def-orchestration` describe the machine; the compiler then lowers the *same* `load-tile` into a local address-space copy, a PCIe transfer, or an NVSHMEM/RDMA network pull, depending on which memory boundary it actually crosses. You reason about the algorithm; Crisp reasons about the fabric.

A topology can be defined with `def-topology`. We'll go over it in a second, but it is essentially a function that returns an `interconnect`. These three examples of a typical single user workstation, a 10 node cluster of a supercomputer, and a mesh might help:

```
;; note this first topology leverages the hardware profile from above.
(def-topology my-workstation ()
  (let  ((main-cpu (compute-unit :id 'xeon-cpu :type :cpu-socket :memory 512GB))
         (main-gpu (compute-unit :id 'h100-tile :type :gpu-tile :memory 64GB :arch :sm_90 :profile nvidia-h100-sxm))
         (pcie-bus (interconnect :id 'host-bus :type :pcie :children (list main-cpu main-gpu))))
    pcie-bus))

(def-topology aurora-cluster (num-nodes)
  (let  (;; The Leaf Nodes (The actual compute and memory)
         (pvc-tile   (compute-unit :id 'pvc-tile :type :gpu-tile :memory 64GB :arch :pvc))
         (xeon-cpu   (compute-unit :id 'xeon-cpu :type :cpu-socket :memory 512GB))

         ;; LEVEL 1: Package Interconnect (The EMIB Bridge)
         ;; Defines the :far distance between two tightly coupled tiles.
         (pvc-pkg    (interconnect :type :p2p 
                                   :children (make-nodes 2 :initial-element pvc-tile)))

         ;; LEVEL 2: Intra-Node Fabric (The Xe-Link)
         ;; Defines the :far distance across the baseboard.
         (xe-fabric  (interconnect :type :p2p 
                                   :children (make-nodes 6 :initial-element pvc-pkg)))

         ;; LEVEL 3: The Host Bus (PCIe or CXL)
         ;; This is where heterogeneity lives. The PCIe bus connects 
         ;; the CPU socket AND the entire GPU fabric together.
         ;; Defines the :host distance.
         (host-node  (interconnect :type :pcie 
                                   :children (list xeon-cpu xe-fabric)))

         ;; LEVEL 4: The Cluster Spine (InfiniBand/Slingshot)
         ;; Defines the :distant optical hop.
         (spine      (interconnect :type :pgas-fabric 
                                   :children (make-nodes num-nodes :initial-element host-node))))
    
    ;; Return the root of the tree
    spine))


(def-topology my-heterogeneous-mesh (w h)
  (let  (;; 1. Define the physical compute unit types
         (pvc-tile   (compute-unit :type :gpu-tile :memory 64GB :arch :pvc))
         (xeon-cpu   (compute-unit :type :cpu-socket :memory 512GB))

         ;; 2. Construct the 2D device-side fabric
         ;; The compiler emits fast 1-step pulls (:p2p), while 
         ;; the metadata provides the logical grid for Crisp macros.
         (main-mesh  (interconnect :type :p2p 
                                   :dimensions (list w h) 
                                   :wrap-around NIL
                                   :children (make-nodes (* w h) :initial-element pvc-tile)))

         ;; 3. Construct the Host Bus (PCIe / CXL) to bridge them
         (host-bus   (interconnect :type :pcie 
                                   :children (list xeon-cpu main-mesh))))
    
    ;; Return the highest-level interconnect as the root
    host-bus))

```

Note that `def-topology` is its own Domain Specific Language (DSL), and supports `make-nodes`, `list` and others forms that are NOT supported in the Crisp kernel language. It uses the same `let` form as Crisp.

The `def-topology` form can take arguments, but CANNOT be templated.

### `:id`

The id keyword is optional, but recommended. It is a symbol that will be used to refer to the node in the topology tree. In `def-orchestration` if you need to tell the compiler where data should be allocated or distributed it will have to be by id.  

### `compute-unit`

```
(compute-unit :type <type> :memory <size> :arch <arch>)
```
The `compute-unit` is a leaf node in a topology tree. The `:type` keyword can be one of
`:gpu-tile` or `:cpu-socket`. These are the only two supported types.

The `:memory` keyword is the amount of memory in that compute unit. It can be specified as a number followed immediately by `GB` or `TB`.  At the moment the `:memory` key is only used if doing "out of core" orchestration, so it is optional if you are not targeting that.

The `:arch` specifier indicated the target architecture. The values are the same as the ones supported by the `--ir-target-arch` flag:

| ID       | Description                    |
|----------|--------------------------------|
| `sm_80`  | NVIDIA Ampere (A100)           |
| `sm_86`  | NVIDIA Ampere (RTX 3000 Series)  |
| `sm_89`  | NVIDIA Ada Lovelace (RTX 4000 Series / L40) |
| `sm_90`  | NVIDIA Hopper (H100 / H200)      |
| `sm_100` | NVIDIA Blackwell Datacenter (B100 / B200 / GB200) |
| `sm_120` | NVIDIA Blackwell Consumer (RTX 5000 Series / PRO 6000) |
| `gen12`  | Intel Gen12                    |
| `dg2`    | Intel DG2 / Alchemist          |
| `pvc`    | Intel Ponte Vecchio            |
| `xe2`    | Intel BattleMage / Lunar Lake  |


The `:profile` specifier indicates a hardware profile. It can be one of the Crisp built-in hardware profiles or any defined by `def-hardware-profile`.  


### `interconnect`

```
(interconnect :type <type> :children <list-of-nodes> &key :dimensions <list> :wrap-around <bool>)
```
The `interconnect` is a branch node in the topology tree. The return value of `def-topology` must be an `interconnect`. 

#### `:type`
The `:type` keyword tells the Crisp compiler's backend exactly which memory visibility boundary it is crossing, dictating how asynchronous memory pulls and synchronization barriers are lowered into hardware instructions. It can be one of:

- `:p2p`
- `:pcie`
- `:pgas-fabric`


##### `:p2p` (Peer-to-Peer Addressing)

This represents a "scale-up" boundary where multiple compute units share Unified Virtual Addressing without host operating system intervention.

* **Hardware Equivalents:** NVIDIA NVLink, Intel Xe-Link, PCIe P2P, or on-package bridges like Intel EMIB (e.g., between tiles on a Ponte Vecchio card).


##### `:pcie` (Host Bus)

This represents the boundary separating device memory from standard system memory.

* **Hardware Equivalents:** The motherboard PCIe bus or CXL interconnects separating the CPU sockets from the GPU fabric.


##### `:pgas-fabric` (Network)

This represents a "scale-out" boundary, connecting discrete nodes across a network where memory must be moved via Remote Direct Memory Access (RDMA) rather than local memory controllers.

* **Hardware Equivalents:** InfiniBand, HPE Slingshot, or standard RoCE cluster spines.


#### `:children`

This is a list of compute-units and or interconnects that are connected by this interconnect.
You can use `make-nodes` if the list is uniform. e.g.,  `(make-nodes 10 :initial-element pvc-tile)`.  Otherwise `(list thing-one thing-two)`.

#### Algorithmic Metadata (Optional)
While the compiler only needs the `:type` to generate bare-metal hardware instructions, advanced Crisp macros (like topological shifts or stencil operations) need to know the logical shape of the network to calculate neighbor IDs. The default is branch and leaf, but for meshes and torus you can optionally supply this metadata to the interconnect:

`:dimensions` - A list representing the logical shape of the fabric (e.g., '(4 4) for a 16-node 2D mesh, or '(2 2 4) for a 3D topology).

`:wrap-around` - A boolean (T or NIL). If T, the topology acts as a Torus, meaning macros that shift data past the edge of the `:dimensions` will loop back to the other side rather than throwing an out-of-bounds error.

Example of a 2D Torus Mesh:
```
(interconnect :type :pgas-fabric 
              :dimensions '(4 4) 
              :wrap-around T 
              :children my-sixteen-host-nodes)
```


def-orchestration
-----------------

For topologically aware synchronization, a `def-orchestration` is required and it must be expanded so that it's allocation directives include either `:distribution` or `:location`.
A single topology should be bound to the result of a `def-topology` function and used with the allocation directives. More than one topology would be an error.


```
(def-topology my-cluster (N)...)
(def-kernel optimized_kernel (matrix weights &out result) ...)

(def-orchestration run-on-cluster (&key node-count)
  (let  ((kernel (gen-optimized_kernel))
         (topo   (my-cluster node-count))

         (mat     (allocate-tensor kernel::matrix
                                   :topology topo
                                   :distribution '(:block (64 64))))
         
         (weights (allocate-tensor kernel::weights
                                   :topology topo
                                   :distribution :replicated))

         (res     (allocate-tensor kernel::result
                                   :topology topo
                                   :location '(xeon-cpu (0 0)))))

    (launch-kernel (kernel mat weights res))))

(gen-run-on-cluster :node-count 16)

```


### `:distribution`

The `:distribution` keyword dictates how a tensor is logically and physically partitioned across the compute units within the specified `:topology`.

Supported distribution strategies include:

- '(:block (<dims>))`: Partitions the tensor into contiguous chunks of the specified dimensions (e.g., `'(:block (64 64))`) and distributes them across the network grid.
- `:replicated`: Duplicates the entire tensor, placing a complete copy on every compute unit within the targeted topology.

When combined with a custom topology, this explicit mapping gives the compiler the dependency awareness needed to automatically generate the underlying NCCL, oneCCL, or raw PGAS signaling required for distributed execution.

### `:location`

The `:location` keyword explicitly pins the allocation of a tensor or buffer to a specific physical node within the hardware architecture.

- Topological IDs: When using a custom `def-topology`, the location targets the symbol assigned to the `:id` of a `compute-unit`. For example, `'(xeon-cpu)` or `'(pvc-tile)`.
- Coordinate Addressing: For multi-node fabrics or meshes, coordinates can be appended to the ID to target a specific node in the logical grid, such as `'(xeon-cpu (0 0))`.
- Default Locations: If you are not utilizing a custom topology (such as for local "Out of Core" orchestration on a single workstation), you can bypass IDs and simply use `:host` or `:device`.

By declaring the exact physical residency, the compiler can evaluate the interconnect boundaries (e.g., `:p2p`, `:pcie`, or `:pgas-fabric`) between nodes. This dictates whether a topologically aware `make-async-barrier` is lowered into a local LLVM-IR address space transfer or a network-level RDMA pull.

### What does this do?

Once a `def-orchestration` is expanded to use a topology then the topologically aware `make-async-barrier` routine and all consumers of those barriers (`load-tile`, `store-tile`, `await` et al) are adjusted by the compiler. If the compiler sees that the data movement requires a simple address space transfer, then the LLVM-IR it lowers handles that. But if it determines that requires a transfer across the PGAS fabric, then it becomes that. Additionally, the kernel signature might be modified to accept an implicit `CUTensorMap`, if required. On the hoisting side, the python example code that is generated will demonstrate how to initialize data with NCCL/OneCCL scatter, launch kernels, initialize a `CUtensorMap` (if reuquired), move data with allreduce and gather.

Out of Core Orchestration
-------------------------

`def-orchestration` can also be used to stage "Out of Core" execution where data is too large to fit on the device and must be pipelined through the system. 

The kernel can be passed "chunks" of a larger Storage Handle. 

There are four steps to make this work:
1. use `allocate-massive-tensor`
2. use `tile-from` to create tiles of that massive tensor
3. use the `:pipeline-stages` key to indicate how many chunks to pipeline.
4. write a kernel that operates on `:align :strided` tensors. 

When this `def-orchestration` is output, memory copies will be initiated for each tile set and the kernel called while the next set is loading. 

Not every Storage Handle needs to be massive and tiled, just those you require pipelining.

You are welcome to use `def-topology` to define a topology, but most Out of Core operations are just for one workstation. In this case, no topology is necessaray, simply use `:location :host` or `:location :device` .


Vector Add Example
```
(def-type stride-vec-t (vector float :align :strided :address-space :global))

;; -- vector_add_chunked --
(def-kernel vector_add_chunked (A B &out C)
  (declare #(stride-vec-t stride-vec-t &out stride-vec-t)
           (global-size :derive-from A :strategy :strided))
    (map-stride #'+ A B C))

;; -- add-interleaved --
(def-orchestration add-interleaved ()
  (let ((VADD_CHUNKED (gen-vector_add_chunked))
        (A (allocate-massive-tensor VADD_CHUNKED::A :location :host))
        (B (allocate-massive-tensor VADD_CHUNKED::B :location :host))
        (C (allocate-massive-tensor VADD_CHUNKED::C :location :host))
        (A-view (tile-from A '(65536) :location :device))
        (B-view (tile-from B '(65536) :location :device))
        (C-view (tile-from C '(65536) :location :device)))
  (launch-kernel  
    (VADD_CHUNKED A-view B-view C-view) :pipeline-stages 2)))
```


Matrix Multiplication Example
```
(def-topology my-workstation () ...)
(def-kernel partial_mult (A-Tile B-Tile &out C-Tile) ...)

(def-orchestration o-o-c-matmul ()
(let ((KERNEL  (gen-partial_mult))
      (topo (my-workstation))
         (A (allocate-massive-tensor KERNEL::A-Tile :topology topo :location '(xeon-cpu)))
         (B (allocate-massive-tensor KERNEL::B-Tile  :topology topo :location '(xeon-cpu)))
         (C (allocate-massive-tensor KERNEL::C-Tile :topology topo :location '(xeon-cpu)))
         (A-tile (tile-from A '(1024 1024) :topology topo :location '(pvc-tile))) 
         (B-tile (tile-from B '(1024 1024) :topology topo :location '(pvc-tile)))
         (C-tile (tile-from C '(1024 1024) :topology topo :location '(pvc-tile))))
  (launch-kernel-matrix-contract A B C (KERNAL A-tile B-Ttle C-tile) :pipeline-stages 2)))

The "super tile" size should be some maximally divisible even number near  (sqrt (/ GPU-VRAM (* pipeline-stages 3))).  Maybe lower GPU-VRAM to 85% to avoid register pressure, etc.
```

### `allocate-massive-tensor`

`(allocate-massive-tensor <VectorType> &key :topology <topo> :location <loc>) => massive-tensor`

`allocate-massive-tensor` means that whatever tensor is being allocated is really big, presumably bigger than the VRAM on the GPU. The expectation is that any kernel will only be able to operate on part of it any one time (see `tile-from` ), never the whole. 

`allocate-massive-tensor` does not support the `:shared` or `:distribution` keys.

If you are not using a custom topology, the `:topology` key can be skipped. Just use `:location :host`.


### `tile-from`

`(tile-from massive-var <SizeExpr> :topology <topo> :location <loc>) => tensor`

Create a tensor view into a massive tensor. This tensor will have the same arity and type as the original, except its `:align` will be `:strided`.

The `:location` arg is a location into the `:topology` value. Or just use `:host`.


### `:pipeline-stages`

The `:pipeline-stages` key is accepted by the `launch-kernel` and `launch-kernel-matrix-contract` forms. The number of tiles used by the kernel will be multiplied by the `:pipeline-stages`. The enqueue of the kernel is interleaved with tile retrieval. 


Primitives
-----------

For users who want to roll their own async operations and don't want topologically aware forms.

### Raw Memory Movement 

```
(cp-async dest src size) -> Lowers to cp.async or sycl::group_async_copy.

(pgas-put dest src size pe) -> Lowers to nvshmem_putmem / shmem_put.

(pgas-get dest src size pe) -> Lowers to nvshmem_getmem / shmem_get.

(pgas-put-nbi dest src size pe) -> Non-blocking implicit put.
```

### Raw Synchronization 

```
(slm-commit) -> Lowers to cp.async.commit_group.

(slm-wait <group-count>) -> Lowers to cp.async.wait_group.

(pgas-quiet) -> Lowers to shmem_quiet().
```

### Fine-Grained Signaling 

```
(pgas-signal dest-flag value pe) -> Lowers to shmem_signal_add or nvshmem_signal_op.

(pgas-wait-until flag condition value) -> Lowers to shmem_wait_until.
```


IMPORTANT NOTES
----------------

Both global semaphores and CUTensorMap need "side channel" support. That will have to be added.  Effects metadata, hoisting, everything.


More Distributions.
For 1.0, Crisp is targeting :distribution values of :block and :replicated.  Ultimately, in some 2.0 version, we may want to expand to include:
- :block
- :block-cyclic
- :halo
- :sparse
- :irregular

Most of these should be realizable in Crisp 1.0 with macros. But for maximum performance, with a capital "P", the compiler will likely need to be involved.



Compilation Flags 
-----------------

These flags didn't make the cut for 1.0


#### `--binary-gpu-target=<ID>` 📝

This flag can be used repeatedly, each occurrence with a different ID. The compiler will compile the .crisp files to a different binary file for each binary target. The binary file name will be `<output-base-name>_<ID>.<extension>`

`ID` can be one of the `--ir-target-arch` flags

Unless the `--merge` or `--join` flags are used, one target file (e.g. `cubin`) is output per `def-orchestration`.  Loose kernels outside of any orchestration have a default one generated for them.

#### `--fat-binary` 📝

This flag requires that the `--binary-gpu-target` flag also be used, or it is ignored.
Whe present the binaries that Crisp produces will be  fat binaries and will also contain the matching IR code (PTX or SPIR-V).

### Compiler Invocations and Files ✅
Each target (for example .spv) has one file output per orchestration. Loose kernels that
are not named in an orchestration are also output, one target file apiece. 

#### `--merge` and `--split`
The `--merge` flag can be used to ensure all the kernels are output into one file for any given target type (like all the kernels in one .spv or one .ptx).
Contrarily, the `--split` flag ensures each kernel gets its won individuaul target file and is 
not joined with any other, regardless of any `def-orchestration`.
It is an error to use both these flags together.

Also note that the metadata and hoisting output is always output per-orchestration. They are uneffected by either flag. 


### `def-parameter` without a default 📝

Endeavour 230 requires every `def-parameter` to have a literal default, whose literal form is the
parameter's type.  A "required" parameter, one the compile must be given with `-D`, would need its type
spelled out instead, perhaps `(def-parameter N :required ulong)`, and an error naming the missing `-D`.
A sentinel default covers most uses until then.

### DLPack beyond CUDA arrays 📝

Endeavour 232 (`crisp_gpu.cuda`) launches Crisp kernels on any framework's CUDA arrays.  Next:
- **Intel GPUs (`kDLOneAPI`).**  A Python Level Zero launcher, sharing the producer's Level Zero / SYCL
  context: a oneAPI USM pointer is valid only in the context that made it.
- **JAX inside `jax.jit`.**  A JAX FFI custom call (`jax.ffi`), the way Triton and Pallas kernels sit in
  jitted programs.  DLPack works only eagerly.
- **More element types.**  complex64 / complex128 (Crisp's `{re, im}` complex should match DLPack's
  layout), bool, and the float8 / float6 / float4 codes where they agree with Crisp's microfloats.  The
  compile API reports those tensors as `aggregate` or not at all today; it would need to name them.
- **A per-kernel alignment figure.**  Today every tensor must start 16-byte aligned, the most any
  generated code assumes.  A kernel with no vector accesses needs only element alignment; the compile
  API could report what each kernel assumed.
- **Clusters and TMA from Python.**  Thread-block-cluster kernels and kernels that need a host-built
  `CUtensorMap` are refused by the Python launcher (as before 232).
- **A "library" hoist:** a C entry point per kernel taking `DLTensor*`, for C++ hosts.
- **The DLPack 1.3 C exchange API** (`__dlpack_c_exchange_api__`): a faster path for consumers than the
  per-call PyCapsule.

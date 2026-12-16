# `--differentiate` ✅


The `--differentiate` flag enables the Crisp Automatic Differentiation (AD) engine. When this flag is active, the compiler performs a reverse-mode transformation on compatible GPU kernels, generating a corresponding gradient kernel (the "adjoint") for every forward kernel defined in the source.



#### Requirements for Differentiable Kernels

To be compatible with `--differentiate`, a kernel must meet the following criteria:

- Explicit Output (`&out`): A differentiable kernel must have at least one `&out` parameter. This parameter represents the "primal" result of the calculation.
- No Recursion: As with all Crisp kernels, recursion is disallowed, which ensures a statically determinable execution graph for the backward pass.
- Opt-out via `forward-only`: If a kernel performs non-differentiable side effects (like logging or specific data-shuffling), it should be marked with `(declare forward-only)`. The compiler will skip gradient generation for these kernels.
- Input Types: Float, double, and integer scalars are all differentiable inputs.
  Integer inputs receive *promoted* adjoints (small ints → `float`, `long`/`ulong` →
  `double`) since gradients are inherently continuous. A kernel whose inputs are
  *exclusively* non-differentiable (e.g. all `ulong` indices with no float math)
  receives a trivial backward — the gradient kernel is still emitted but contains
  no chain-rule computation.
- Composite Inputs: Records, structs (including nested), tensors, cells, and
  soa-vectors are all supported at the kernel boundary. See "Generated Gradient
  Signature" below for how each is paired with its adjoint.
- Vectors of structs ✅ (endeavour 224): a vector or rank-1 tensor of a struct
  differentiates like a soa-vector -- its gradient is a vector of `S_ADJ`, and a
  member read `(m~ v i)` scatters its adjoint with
  `(atomic-add! (m~ v_GRAD i) adj)`.  An element copy `(let ((z (~ v i))) ..)` is
  fine.  A struct VALUE (a call's result, an operator on structs, an element handed
  to a function) is scalarized before the walk: one real per member, and every
  template function or struct operator that takes or returns a struct is inlined.
  A struct element passed whole to a plain (non-template) `def-function`, and a
  cell of a struct, are refused rather than differentiated -- a struct element has
  one adjoint per member, and before 224 they silently got one.  Complex numbers
  ([Complex Numbers](#complex-numbers-)) are the main user.
- Parameter names: no parameter may be spelled `<P>_grad` for another parameter
  `P`. Crisp symbols are case-insensitive, so in the backward kernel that name *is*
  the generated gradient of `P`, and one would silently shadow the other. The
  compiler refuses it: "… has the name the backward kernel gives the gradient of
  parameter P". Rename it (`dout`, not `out_grad`).
- Control flow: `if` / `when` / `unless` / `cond`, `let`, and `dotimes` all
  differentiate, as do their uniform `+` variants — `if+`, `when+`, `unless+`, and
  `dotimes+`. The backward pass mirrors the forward control flow; a uniform `+`
  condition or loop bound is a *forward-time* concern, already discharged before the
  gradient runs, so the generated backward loop is a plain `dotimes` and the backward
  branch a plain `if`. Value-producing conditionals (e.g.
  `(set! (~ res) (if+ cond a b))`) propagate the result adjoint into whichever branch
  was taken; an untaken `when+`/`unless+` contributes zero gradient.
- Reassignment and in-place reductions: a `set!` of a scalar local, and a reduction that
  leaves its result in its own variable (`reduce-warp`, `reduce-workgroup`), are
  differentiated against the value the variable held *at that point*. The backward pass
  replays them, so a later `(* v v)` sees the reduced `v`, and a copy `(let ((v0 v)) ...)`
  passes its gradient back to `v`. This holds for straight-line code; a reassignment inside
  an `if` or loop body is not verified yet.


#### The Generated Gradient Signature

The backward kernel's signature mirrors the forward kernel's, with each
differentiable parameter paired to a corresponding adjoint. The shape of that
pairing depends on the parameter's type.

##### Scalar primals

For a forward kernel with scalar inputs and outputs:

```
;; Forward:
(def-kernel foo (A B &out C D) ...)
;; Generated Backward:
(def-kernel foo_grad (A B C D C_grad D_grad &out A_grad B_grad) ...)
```

- Primals (A, B, C, D): The original inputs and outputs are provided so the
  backward pass can use them to compute local derivatives.
- Incoming adjoints (C_grad, D_grad): The seed gradients flowing back from
  downstream. Carry the *promoted* type of their primal.
- Outgoing adjoints (A_grad, B_grad): The computed input gradients,
  populated via the chain rule.

##### Promoted adjoint types ✅

An adjoint does not always carry its primal’s type.  Where it differs, the adjoint is
**promoted** — it holds a wider float than the value it is the gradient of:

| primal element | adjoint element | why |
| :--- | :--- | :--- |
| `half`, `bfloat16` | `float` | 16-bit weights, 32-bit gradients (see below) |
| `long`, `ulong` | `double` | an integer has no gradient of its own type |
| smaller integers | `float` | likewise |
| `float`, `double` | unchanged | already wide enough |

**16-bit weights, 32-bit gradients.**  When a kernel’s inputs are `half` or `bfloat16`, its
backward kernel’s gradient values are `float`.  This is the industry-standard arrangement —
PyTorch’s AMP keeps fp32 master gradients for fp16 forward weights — and Crisp applies it at
both altitudes where an adjoint lives: the kernel-boundary `<param>_GRAD` slots the host
allocates, and the operand adjoint tiles in shared memory that accumulate contributions before
the gradient scatter.

Either of two reasons would be sufficient on its own:

- **Precision.**  A gradient element accumulates one contribution per `(m, n)` pair.  fp16
  carries roughly three decimal digits, so summing hundreds of terms into it loses far more
  than the forward pass ever does.
- **The scatter must be an fp32 atomic.**  A half-typed `atomicrmw fadd` obliges the module to
  declare `SPV_EXT_shader_atomic_float16_add`, and IGC’s SPIR-V reader refuses to *load* a
  module that declares it — so on Intel the kernel does not run at all.

> **ABI consequence.**  A 16-bit kernel’s backward writes **fp32** gradient buffers, so a host
> allocating them must size for **4 bytes per element**, not 2.  That is the intended
> consequence of the rule, not an implementation detail.

`float` and tf32 kernels are unaffected — a 32-bit float is not narrow, so their backward
signatures are byte-for-byte what they have always been.

##### Records at the kernel boundary

A record parameter is destructured into one `&out` grad-cell per leaf field.
Nested records recurse field-by-field. Given:

```
(def-record Point ((x float) (y float)))
(def-kernel foo (P &out C) ...)
```

the generated backward exposes one grad-cell per primitive leaf:

```
(def-kernel foo_grad (P C C_grad &out P.x_grad P.y_grad) ...)
```

##### Structs at the kernel boundary (Shadow Structs)

Unlike records, structs are *not* destructured — they cross the boundary as a
single value. To carry their gradient, the compiler auto-mints a paired
**shadow struct** for every `def-struct NAME`: a parallel struct named
`NAME_ADJ` with each field replaced by its promoted adjoint type. Nested
structs recursively reference the inner struct's shadow.

Given:

```
(def-struct Point ((x int) (y float)))     ;; auto-mints Point_ADJ with
                                            ;; (x float) (y float)
(def-kernel foo (P &out C) ...)
```

the backward kernel carries a single `&out` cell of the shadow type:

```
(def-kernel foo_grad (P C C_grad &out P_adj) ...)
```

where `P_adj` is `(cell Point_ADJ :address-space :global)`. The backward
walk writes per-field adjoints into the shadow's fields, then a final
`set!` lands the assembled shadow.

##### Tensors and cells at the kernel boundary

Tensor and cell primals are paired by a same-shape grad-handle whose element
type is the promoted adjoint type. Accumulation into indexed slots uses
atomic-add by default (or `set!` under `one-thread-per-element`).

##### soa-vectors at the kernel boundary ✅

A soa-vector of `S` is, mathematically, one vector per member of `S`, sharing one
buffer. Its gradient follows from two existing rules: `(x~ sv i)` is a read through
the member view `(x~ sv)`, and the adjoint of a view is the same view of the adjoint.
So a soa-vector primal is paired with a soa-vector gradient **over the shadow struct**
(see Shadow Structs above), with the same address space and alignment:

```
(soa-vector S :address-space :global :align :compact)       ;; primal
(soa-vector S_ADJ :address-space :global :align :compact)   ;; its gradient
```

The signature follows the vector convention, with a soa-vector in a vector's place:

```
(def-struct sample (x float) (w float))

(def-kernel soa_sq (sv &out out)
  (declare #'((soa-vector sample :address-space :global :align :compact)
              &out (vector float :address-space :global :align :compact))
           (global-size :set-to 4))
  (let ((i (get-global-id 0)))
    (set! (~ out i) (+ (* (x~ sv i) (x~ sv i)) (* 3.0 (w~ sv i))))))

;; Generated Backward (sv_GRAD is a (soa-vector sample_ADJ ...)):
(def-kernel soa_sq_grad (sv out out_GRAD &out sv_GRAD) ...)
;;   x~ of sv_GRAD at i  +=  2 x[i] out_GRAD[i]
;;   w~ of sv_GRAD at i  +=  3 out_GRAD[i]
```

A soa-vector `&out` works the same way in the other direction: its seed
`out_GRAD` is a `(soa-vector S_ADJ ...)` and a member write `(set! (x~ out i) v)`
sends `(x~ out_GRAD i)` back into `v`.

**Member types.** Each member of `S_ADJ` has the promoted adjoint type of its
member in `S` (the table above): `float` and `double` are unchanged, integers
become `float` (`long` / `ulong` become `double`), and `half` / `bfloat16` become
`float`. So the gradient's layout can differ from the primal's:

```
(def-struct mix (x float) (n int) (h half))   ;; mix_ADJ is (x float) (n float) (h float)
```

> **ABI consequence.** A host allocates a soa-vector gradient by the layout of
> `S_ADJ`, not `S`: the `h` array above is 4 bytes per element in the gradient and
> 2 in the primal. When every member is 32 or 64 bits wide, the two layouts are
> identical.

**What differentiates.** Every soa-vector operation that reads or writes members:

- reading a member, `(x~ sv i)`, from a soa-vector input;
- writing a member of a soa-vector `&out`, by `set!` or by a linear atomic
  (`atomic-add!`, `atomic-sub!`);
- a member view bound in a `let`, `(let ((xs (x~ sv))) ... (~ xs i) ...)`, read or
  written;
- `get-struct` of an input element, read through its members,
  `(let ((s (get-struct sv i))) ... (x~ s) ...)`;
- `loop-soa-stride`;
- a scratch soa-vector (`make-scratch-soa-vector`) used through
  `(m~ tile i)`;
- a soa-vector parameter of a `def-function`, which becomes a gradient handle
  (see Sub-Function Differentiation).

The member-view, `get-struct` and scratch forms are rewritten to plain member
accesses before the backward pass. That rewrite is sound only for the simple
form: the view, copy or scratch is bound once and never `set!`, and the
soa-vector is never rebound.

**What does not.**

- Writing a member of a soa-vector *input* is refused, as a `(set! (~ A i) ...)`
  into a vector input is: the kernel would change the very value it is being
  differentiated against.
- A kernel that changes a soa-vector in place has no `&out`, so it has no backward.
  Give it an `&out` soa-vector instead.
- A `get-struct` copy that is written is not differentiable.
- A templated `def-function` with a soa-vector parameter must be instantiated
  explicitly, `(gen-NAME S)`, when the kernel is differentiated: the backward is built
  before the forward deduces `S` from the call (BUG 190).


#### Memory Safety and Accumulation

Because multiple threads may contribute to the gradient of a single input element (a common occurrence in "scatter" operations), the generated gradient kernel defaults to using Atomic Operations for all writes to `&out` gradient handles. This ensures mathematical correctness even in complex, non-injective mappings.

However, if the kernel strategy is declared as `one-thread-per-element`, then the generated gradient kernel will use `set!` instead of atomic operations.

#### Sub-Function Differentiation

`def-function`s called from a differentiable kernel are themselves
differentiated. Each receives a `_GRAD` companion whose signature uses a
**mixed convention**:

- Scalar contributions return through Crisp's multi-value return — the
  `_GRAD` function's primary return is the original return value, with
  per-scalar-input gradients trailing.
- Handle contributions (tensors, cells, soa-vectors) are passed as additional
  `&out` grad-handles, since their gradient lands by atomic accumulation at
  indexed slots rather than by value. A soa-vector's grad-handle is a
  `(soa-vector S_ADJ ...)`, as at the kernel boundary.
- Record and struct sub-function arguments use the same conventions as at
  the kernel boundary (per-field grad cells for records, shadow-struct
  cells for structs).
- At the call, each gradient is converted to the type the other side declares.
  A `_GRAD` companion's seeds and gradients have their *promoted* types: an
  integer return or an active integer parameter has a `double` gradient (`long`,
  `ulong`) or a `float` one, and a `float` function's gradients are `float`. When
  the caller's chain has a different type, a `float` chain calling a function that
  returns `ulong` for example, the seed is widened on the way in and the gradient
  narrowed on the way out. Where overloads of the function disagree, nothing is
  converted.

This mixed convention lets the backward pass thread gradients through
helper functions without forcing tensor-shaped gradients onto the
multi-value return path.



#### Implementation Note for the User

The `--differentiate` flag significantly increases the complexity of the generated SPIR-V, as it effectively doubles the logic and may increase register pressure to store intermediate "primal" values. Use the `check-registers` and `check-divergence` flags in conjunction with `--differentiate` to ensure your adjoint kernels remain performant on your target hardware.

#### Output File Naming

When using the `--differentiate` flag, the compiler will append `_grad` to the output filename. For example, if compiling `my-kernel.crisp` with `--differentiate` and the `--ir-target=spv` flag, the output file will be named `my-kernel_grad.spv`.



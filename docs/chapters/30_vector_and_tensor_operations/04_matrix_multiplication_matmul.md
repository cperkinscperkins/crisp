# matrix multiplication (matmul) 📝


Matrix multiplication (`matmul`) is an operation that takes two matrices and produces a new matrix.
Each element in the resulting matrix is the dot product of a row from the first matrix and a column from the second matrix. 
It's the fundamental operation for transforming data in linear algebra, used for tasks like 
rotating and scaling vectors in 3D graphics or applying weights in a neural network.

#### matmul 📝

> **This is the high-level convenience form, and it is not the fast path.**  For tensor-core /
> DPAS matrix multiply — register tiles, `mma-accumulate-via-tile`, async staging, rings, warp
> specialization and both vendor optimization arcs — see
> [Matrix Multiplication](#matrix-multiplication) under Topologically Aware Compilation below.

`(matmul A B)`

Crisp provides a `matmul` function. It takes two arguments, they are both matrices,
which are just 2D `tensor`. Note using `matmul` requires that the calling kernel
is enqueued with an arity of 2.

Note also that the inner dimensions must match.  For example multipling
a `2x3` matrix by a `3x4` is allowed, because the "inner" number is `3`.
But conversely, multiplying a `3x4` by a `2x3` matrix is NOT allowed because
the inner dimension (`4` and `2`) are not equal.



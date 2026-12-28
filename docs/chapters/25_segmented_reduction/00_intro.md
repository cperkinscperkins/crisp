# Segmented Reduction ✅


Ragged data is everywhere: the rows of a sparse matrix, the edges of each node of a graph, the tokens of
each sequence in a batch, the points of each cell in a grid.  A segmented reduction folds each segment to
one value.  Crisp takes the segments in either of the two usual representations:

- **CSR offsets** (row pointers): segment s is `vals[offsets[s]] .. vals[offsets[s+1] - 1]`.  This is what
  PyTorch's `segment_csr`, CUB's `DeviceSegmentedReduce` and every CSR sparse format use.
- **Head flags**: one flag per element, nonzero where a segment starts.

```
vals      #( 3  1  5  2  8  4  7  9)
flags     #( 1  0  0  1  0  1  0  0)   <- nonzero starts a segment
offsets   #( 0        3     5        8)   <- the same segments as CSR row pointers
out       #( 9       10    20)         <- (3+1+5) (2+8) (4+7+9)
```

| vals:     | `3`       | `1` | `5` | `2`     | `8` | `4`       | `7` | `9` |
| :---      | :---      | :-- | :-- | :---    | :-- | :---      | :-- | :-- |
| flags:    | `1`       | `0` | `0` | `1`     | `0` | `1`       | `0` | `0` |
| segments: | `(3+1+5)` |     |     | `(2+8)` |     | `(4+7+9)` |     |     |
| out:      | `9`       |     |     | `10`    |     | `20`      |     |     |

**The binop.**  Every segmented form is built on the scans of the next chapter.  Each folds a segment
left to right, so its binop need only be **associative**; it need not commute (see *Binop-Type,
Commutativity and Associativity* and the scan chapter).  An order-dependent binop such as "the last
nonzero wins" gives the in-order answer.  The result is deterministic for a given strategy.


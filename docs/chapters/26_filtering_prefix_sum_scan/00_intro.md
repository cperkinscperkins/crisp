# Filtering / Prefix-Sum Scan ✅


A prefix sum turns "one value per element" into "the total of everything before me": a vector of matches
(1) and misses (0) becomes each match's place in a compact list.  Scans are the building block of stream
compaction (filter), radix sort, segmented reductions, histograms and allocation.

Crisp's scans are **value-shaped**, like the reduce family.  Each thread brings one value, and after the
scan its variable holds its prefix.  There is one form per level: a warp, a workgroup and a whole vector.

```
match   #(0 1 0 1 1 0)
:exclusive  #(0 0 1 1 2 3)   <- matches before me: each match's place in the compact list
:inclusive  #(0 1 1 2 3 3)   <- matches up to and including me (the default)
```

**The binop must be associative.  It need not be commutative.**  Every scan, at every level, combines
the earlier values on the LEFT: `(fn earlier later)`.  Order-dependent binops therefore give the in-order
answer: "the last nonzero wins", for example, or a 2x2 matrix product.  A *reduction's* binop must
also commute (see *Binop-Type, Commutativity and Associativity*).


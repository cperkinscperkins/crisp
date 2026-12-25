# when-thread-in-warp-is ✅

```
(when-thread-in-warp-is lane <expr>)
```
Runs `<expr>` in lane `lane` of every warp.  Lanes are numbered in one dimension, so this takes one id: an
atom, or a computed lane in a list of its own, `((- n 1))`.  A warp collective inside it is refused.




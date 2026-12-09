# Branching ✅


Crisp has the same four basic branching expressions as Common Lisp: `if` , `when`, `unless`, and `cond`

They each operate similarly: first evalute a predicate expression, and if true, then execute 
some consequent. With variations for multiple checks, multiple statements, etc.  
( `unless` checks the predicate for being `false`, not `true`).

#### `cond` default ✅
The default case for `cond` is not `T` like it is in Common Lisp. That would be too confusing 
with the very common `T` used for templating.  Instead in Crisp, `cond` uses `else` as the default case.

#### + variant ✅
The `+` variant checks that the predicate expression is uniform across the entire warp. If the compiler
detects that it is not, it will emit an error. This variant is EXTREMELY USEFUL when developing 
high performance non-diverging code. 




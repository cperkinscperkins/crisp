# barrier deadlock checks ✅


Crisp automatically tries to analyze other thread divergences and barriers looking for deadlock potential.

It will examine the Crisp branching control flow constructs (like `if` and `cond` etc) to 
see if perhaps a barrier is performed in one branch but not another, and warn about it.  




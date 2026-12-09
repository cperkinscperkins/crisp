# Assist defmacro Development 📝


Crisp has some constructs that are useful to developers leveraging `defmacro` and needing
to navigate the Crisp-specific terrain.




#### `is-logging?` ✅

`(is-logging?) => T or nil`

Returns true if the file is being compiled with the `--logging-output` flag 

#### `is-runtime-checking?` ✅
`(is-runtime-checking?) => T or nil`

Returns true if the file is being compiled with the `--runtime-checks` flag

#### `is-set?` ✅
`(is-set? someVar) => T or nil`

Used to check `&optional` and `&key` values before use.

Note that if the value has a default set, then is-set? is unnecessary, it will
always be True.
```
(def-function someone (&optional a)
  (declare #'(&optional int => int))
  (when+ (is-set? a)
    ;; do something
    ...))

(def-function needless (&optional (a 100))
  (declare #'(&optional int => int))
  (if (is-set? a)   ; '(is-set? a) is T by virtue of the default value (100)
    (do-something)
   (never-called))) 
```


#### `(declare (grid-level))` ✅

This was mentioned earlier, under  [Grid Level Operations](#grid-level-operations)
A macro can add this declaration to a `progn` when doing grid level ops, and then the compiler
will ensure the proper call context restrictions are observed.

#### `(declare (warp-convergent))` and `(declare (workgroup-convergent))` 📝


The `(declare (XXXX-convergent))` tag is a safety contract between your new macro and the Crisp compiler's static analyzer.
When you add this declaration, you are "tagging" your macro and telling the compiler:
> "This code block MUST be called by all threads in its group (warp or workgroup) to avoid a deadlock. You (the compiler) are now responsible for ensuring this rule is followed."

This tag enables Crisp's `(check-divergence)` static analysis. The compiler will then throw a compile-time error if an end-user tries to call your macro from inside a divergent branch (like a `(when (< (get-local-id 0) 10) ...)`).

Many constructs in Crisp, like `sync-workgroup` or shuffle operations, automatically inject the appropriate "taint", 
so you don't need this declaration when those are present. But it is easy to write a macro that _assumes_ warp or workgroup wide operation. In that case, use the declaration so the compiler will help users of your macro. 



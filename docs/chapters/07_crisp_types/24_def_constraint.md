# def-constraint ✅


`def-constraint` is the same, except that it returns `true` or `false`.  A constraint can be used wherever a
built-in predicate can: in `c-t-assert` today, and in `type-is` when that comes.

```
(def-constraint fits-in-32? (T)
  (<= (sizeof T) 4))

(def-constraint is-point-like? (T)
  (and (type-has-prop? T 'x) (type-has-prop? T 'y)))

(c-t-assert (fits-in-32? (unsigned-of short)) "a uint fits in 32 bits")
```

Two helpers for writing constraints:

- `(type-has-prop? T 'name)`: true when a value of type `T` has a member read as `(name~ v)` -- a struct's or
  record's member, a storage handle's property (`length`, `element-type`, ...).  A scalar has none.  The name
  is quoted.
- `(is-substitutable-for? S B)`: true when a value of type `S` may be passed where `B` is expected -- the same
  type, or a derived type by its `:subst` (the check the compiler makes for arguments):

| `:subst`        | `(is-substitutable-for? derived-T original-T)` | `(is-substitutable-for? original-T derived-T)` |
|-----------------|------------------------------------------------|------------------------------------------------|
| `:no`           |  false                                         | false                                          |
| `:equal`        |  true                                          | true                                           |
| `:descendant`   |  true                                          | false                                          |
| `:ancestor`     |  false                                         | true                                           |

A constraint may take several parameters, e.g. `(def-constraint same-size? (A B) ...)`; such a one is called
in a `c-t-assert`, as `type-is` gives its predicate one type.


    

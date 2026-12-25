# when-is-last-workgroup ✅

`when-is-last-workgroup` captures the "last block standing" pattern. It provides a mechanism to elect a single workgroup to perform a final action after all other workgroups have completed their primary tasks up to that point. It does not cause other workgroups to wait. You can think of the other workgroups as party guests that continue on home, leaving the last one to whatever work is in the block.

It uses an internal atomic counter to determine which workgroup is the last to arrive at this point in the kernel. The body of the `when-is-last-workgroup` is then executed only by the threads within that single, elected workgroup. This is useful for performing a final, small reduction or cleanup step on data that has been prepared by all workgroups.
When it reaches the last workgroup, then the body of `when-is-last-workgroup` begins.   

```
(when-is-last-workgroup () ...)
(when-is-last-workgroup (id) ...)               ; id: the elected workgroup's linear id
(when-is-last-workgroup (x-id y-id) ...)        ; its per-dimension ids
(when-is-last-workgroup (x-id y-id z-id) ...)
```

Unlike the rest of the family, the list here holds BINDINGS -- names for the elected workgroup's ids --
not ids to compare.  So it is always a list: `()` when you need no names.

- Everything every workgroup wrote before the `when-is-last-workgroup` is visible inside its body.
- The body may hold collectives (`sync-workgroup`, `reduce-workgroup`, ...): the whole elected workgroup
  enters.
- It is itself a collective (it holds barriers), so it cannot sit under a thread-divergent condition.
- Each `when-is-last-workgroup` holds its own counter, an implicit global scratch cell (zeroed by the host
  code); the elected workgroup puts it back to 0, ready for the next launch.

Example:
```
 ; lots of things being done by many threads and workgroups
 (when-is-last-workgroup (wg-id)
   ; now continue, knowing that "lots of things" are done everywhere.
   ...)
```

Implementation Notes

It is the same last-man election `grid-reduce!` uses (one shared ticket form), with the release made by
every thread, since the body may read what any thread wrote:
```
;; counter: an implicit (make-scratch-cell uint :address-space :global), zeroed by the host
;; flag   : an implicit (make-scratch-cell uint)  -- local memory
(mem-fence)                          ; RELEASE: every thread
(sync-workgroup)
(when-thread-in-group-is 0
  (mem-fence)
  ;; atomic-add! yields the value BEFORE the addition: exactly one workgroup draws total-1
  (set! (~ flag) (if (= (atomic-add! (~ counter) 1u) (- (to-uint (get-total-groups)) 1u)) 1u 0u)))
(sync-workgroup)                     ; publish the verdict to the workgroup
(when+ (= (~ flag) 1u)               ; the losers fall through and retire
  (mem-fence)                        ; ACQUIRE: every thread of the elected group
  (when-thread-in-group-is 0 (set! (~ counter) 0u))   ; ready for the next launch
  ;; body of when-is-last-workgroup
  )
```




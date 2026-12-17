# Limits and refusals 📝


Each of these is a compile error that says what to do:

| Kernel | Error says |
|---|---|
| N not a power of two, or above 4096 | the tile's N must be a power of two from 2 to 4096 |
| the tile is not workgroup scratch (a `:global` vector, say) | the tile must be workgroup scratch (`make-scratch-vector` / `make-scratch-soa-vector`) |
| the elements are not `(complex T)` | the tile's elements must be `(complex T)` |
| `fft!` under a thread-divergent conditional | the barrier rule: it cannot appear inside a thread-divergent conditional |
| no literal `(local-size :set-to W)` | `fft!` needs a literal `(local-size :set-to W)` |
| `:norm :bogus` | `:norm` must be one of `:backward :ortho :forward :none` |
| `:batch 2` | `:batch` greater than 1 is not supported yet |


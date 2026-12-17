# Functions ✅


| Operation                 | Result                                                          |
|---------------------------|-----------------------------------------------------------------|
| `(conjugate z)`           | $a - bi$ for $z = a + bi$                                       |
| `(magnitude z)`, `(abs z)`| $\sqrt{a^2 + b^2}$, a real                                      |
| `(magnitude-squared z)`   | $a^2 + b^2$, a real -- no square root, and smooth at 0          |
| `(phase z)`               | $\operatorname{atan2}(b, a)$, a real in $(-\pi, \pi]$           |
| `(exp z)`                 | $e^a(\cos b + i \sin b)$                                        |
| `(log z)`                 | $\log\lvert z\rvert + i\,\operatorname{phase}(z)$ -- principal branch |
| `(sqrt z)`                | the principal square root (real part $\ge 0$)                   |
| `(sin z)`, `(cos z)`      | $\sin a\cosh b + i\cos a\sinh b$, $\cos a\cosh b - i\sin a\sinh b$ |

`log` and `sqrt` cut along the negative real axis, as C99 and numpy do.


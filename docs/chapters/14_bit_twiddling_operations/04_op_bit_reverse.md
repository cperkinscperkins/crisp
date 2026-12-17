# `op-bit-reverse` ✅

Reverses the bits of an integer -- all 32 of a `uint`, all 64 of a `ulong` -- in one instruction
(PTX `brev`, SPIR-V `OpBitReverse`).  The result has the operand's type.  It carries no gradient
under `--differentiate` (an integer result).
```
(op-bit-reverse #xFFFF0000) -> #x0000FFFF
```


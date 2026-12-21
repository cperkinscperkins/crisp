# Real input: two signals in one transform ✅


There is no `rfft` yet (below), but real input does not have to waste half of every transform.  Put
two real signals a and b into one complex tile, z = a + i b, and after `(fft! tile)`, with Z its spectrum:

```
A_k = (Z_k + conj Z_{N-k}) / 2          B_k = (Z_k - conj Z_{N-k}) / (2i)          (Z_N = Z_0)
```

The inverse runs the same trick backwards: put `Ya_k + i Yb_k` at k and `conj(Ya_k) + i conj(Yb_k)` at
N - k (the DC term real), `ifft!`, and the real and imaginary parts of the result are the two real
outputs.  It is plain user code.  The first kernel of the FNO-1d benchmark (`benchmarks/fno/crisp/`)
transforms two channels this way and keeps only the 16 lowest modes of each:

```lisp
(def-kernel fno_spectral_in (v &out xs)
  (declare #'((vector float :address-space :global :align :compact)
              &out (vector (complex float) :address-space :global :align :compact))
           (global-size :set-to 262144)
           (local-size :set-to 128))
  (let ((tile (make-scratch-vector (complex float) 1024))
        (wg (get-workgroup-id 0))
        (b (/ wg 32ul))
        (p (- wg (* 32ul b)))
        (ca (+ (* 64ul b) (* 2ul p)))
        (cb (+ ca 1ul))
        (t0 (get-local-id 0)))
    ;; z = v[b, 2p] + i v[b, 2p+1]
    (dotimes (r 8)
      (let ((n (+ t0 (* (to-ulong r) 128ul))))
        (set! (real~ tile n) (~ v (+ (* 1024ul ca) n)))
        (set! (imag~ tile n) (~ v (+ (* 1024ul cb) n)))))
    (fft! tile)
    ;; two-for-one: thread k < M owns mode k
    (when (< t0 16ul)
      (let ((k t0)
            (nk (logand (- 1024ul k) 1023ul))
            (zr (real~ tile k))
            (zi (imag~ tile k))
            (wr (real~ tile nk))
            (wi (imag~ tile nk)))
        (set! (real~ xs (+ (* 16ul ca) k)) (* 0.5 (+ zr wr)))
        (set! (imag~ xs (+ (* 16ul ca) k)) (* 0.5 (- zi wi)))
        (set! (real~ xs (+ (* 16ul cb) k)) (* 0.5 (+ zi wi)))
        (set! (imag~ xs (+ (* 16ul cb) k)) (* 0.5 (- wr zr)))))))
```

Its partner (`fno_layer_out*.crisp`) mixes the modes, packs the Hermitian spectrum, runs `ifft!` and
finishes the layer.  The whole layer runs 1.16-4.5x faster than the PyTorch reference on an H100 (B = 256 .. 20), and both
kernels are differentiable (`benchmarks/REPORT-fno.md`, `tests/spec/226-working-FNO/`).


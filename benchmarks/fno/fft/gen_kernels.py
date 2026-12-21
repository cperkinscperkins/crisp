"""Endeavour 225 step 5: the batched-FFT benchmark kernels, one N-point transform per workgroup."""
CONFIG = {64: 32, 256: 32, 1024: 128, 4096: 512}      # N -> W (one thread per radix-8 group, >= 32)
TOTAL = 1 << 22                                         # points per launch (32 MB in, 32 MB out)
for n, w in CONFIG.items():
    rounds = n // w
    src = f''';; Endeavour 225 step 5 benchmark: batched C2C FFT, one {n}-point transform per workgroup of {w}.
(def-kernel fft_batch (xs &out ys)
  (declare #'((vector (complex float) :address-space :global :align :compact)
              &out (vector (complex float) :address-space :global :align :compact))
           (global-size :set-to {TOTAL // n * w})
           (local-size :set-to {w}))
  (let ((tile (make-scratch-vector (complex float) {n}))
        (base (* (get-workgroup-id 0) {n}ul))
        (t0 (get-local-id 0)))
    (dotimes (r {rounds})
      (let ((i (+ t0 (* (to-ulong r) {w}ul))))
        (set! (real~ tile i) (real~ xs (+ base i)))
        (set! (imag~ tile i) (imag~ xs (+ base i)))))
    (fft! tile)
    (dotimes (r {rounds})
      (let ((i (+ t0 (* (to-ulong r) {w}ul))))
        (set! (real~ ys (+ base i)) (real~ tile i))
        (set! (imag~ ys (+ base i)) (imag~ tile i))))))
'''
    open(f'fft_n{n}.crisp', 'w', newline='\n').write(src)
    print(n, w, TOTAL // n)

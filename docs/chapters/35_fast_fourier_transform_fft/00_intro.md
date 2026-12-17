# Fast Fourier Transform (FFT) 📝


Crisp's FFT is one you call **inside your own kernel**.  `(fft! tile)` transforms a workgroup's
scratch tile of `(complex T)` in place; `(ifft! tile)` transforms it back.  Because the transform
runs where your data already is, a kernel can load a signal, transform it, work on the spectrum,
transform back and store the result -- one kernel, one trip through global memory.  That fusion is
the point: a spectral filter, an FFT convolution, or the spectral layer of a Fourier Neural Operator
is load -> FFT -> pointwise -> inverse FFT -> store, and none of it needs a global round trip in
between.  NVIDIA's cuFFTDx library is the same idea.

Unlike a library FFT, `fft!` is **differentiable**.  It is a built-in with its own gradient rule (the
FFT is linear, so its backward pass is another FFT), so a kernel that uses it can be compiled with
`--differentiate` like any other.

What Crisp does not provide: FFTs larger than one workgroup's tile.  A multi-pass FFT over global
memory (the "four-step" algorithm, or a host-side library such as cuFFT or oneMKL) is an exercise
left to the reader.

```lisp
;; A low-pass filter: one 256-point signal per workgroup, 4 signals.
(def-kernel lowpass_256 (xs &out ys)
  (declare #'((vector (complex float) :address-space :global :align :compact)
              &out (vector (complex float) :address-space :global :align :compact))
           (global-size :set-to 512)          ; 4 workgroups of 128 threads
           (local-size  :set-to 128))
  (let ((tile (make-scratch-vector (complex float) 256))
        (base (* (get-workgroup-id 0) 256ul))
        (t0   (get-local-id 0)))
    (dotimes (r 2)                            ; 256 points over 128 threads
      (let ((i (+ t0 (* (to-ulong r) 128ul))))
        (set! (~ tile i) (~ xs (+ base i)))))
    (fft! tile)                               ; forward, in place
    (dotimes (r 2)
      (let ((k (+ t0 (* (to-ulong r) 128ul))))
        (when (and (> k 32ul) (< k 224ul))    ; drop the high frequencies
          (set! (~ tile k) (make-complex :real 0.0 :imag 0.0)))))
    (ifft! tile)                              ; inverse, scaled by 1/256
    (dotimes (r 2)
      (let ((i (+ t0 (* (to-ulong r) 128ul))))
        (set! (~ ys (+ base i)) (~ tile i))))))
```

No `sync-workgroup` is needed around `fft!`: it synchronizes the workgroup when it starts (so every
thread's writes to the tile are in) and when it ends (so every thread can read any element of the
result).


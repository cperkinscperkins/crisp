# Not here (yet)


- Real-input transforms (`rfft` / `irfft`: N real points to N/2+1 complex ones), which is what most
  machine-learning code uses.
- 2-D and N-D transforms.
- Sizes that are not powers of two (radix 3, 5, 7; Bluestein).
- FFTs larger than a workgroup's tile (above).


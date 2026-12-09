# One Thread Per Element ✅


When the host enqueue's a kernel it will set up the global work size, which means the host is deciding how
many threads will run your kernel.  One common strategy for simpler (and faster) kernels is to simply 
have the kernels work execute exactly once per thread. No other looping is required.  

For example, if we have a vector of 1024 items that need some work done on them, we schedule
that same number of threads: 1024. Each thread works on just one element of the vector.

This strategy is simple and flexible. While it can scale to any desired size, it 
performs suboptimally for very big kernels or very large thread work sizes. 
If a One Thread Per Element strategy works for your workload, then almost certainly
a Grid Stride will also work (see below) and that will be more performant for larger 
sized vectors. And most performant of all would be to leverage Data Interleaving (see below), 
though that requires considerably more effort to orchestrate host side.  



#### Size Matters

In one of the examples above, we used 1024 as the vector size and the matching thread count. That's convenient
for an example because that number is a multiple of 32 and 64, the most common warp sizes. 

When hoisting a kernel the most performant choices that maximize GPU throughput use a "local_work_size" that is both
a power of two and a multiple of the GPU warp size (32 or 64).  So typically 64, 128, or 256.  And the global work size,
the actual number of threads that will be spawned, should be a multiple of that.

But what to do if the size of your problem is NOT an even multiple of one of these nice choices?  In this case, the kernel 
should definitely use `check-thread-bounds` and the host code that hoists it should round up whatever thread count they are 
requesting to the next muliple of a nice local_work_size.




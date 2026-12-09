# Fast Compilation ✅

Compilation speed is one of the prime goals of the Crisp compiler. There are things you can 
do to maximize compilation performance.

#### Single Pass

`--single-pass` compilation is faster than multi-pass. Use `--re-output-crisp` if necessary to prepare for this.



#### multiple .crisp files

`$ crisp-compile.exe library.crisp app.crisp`

Multiple `.crisp` files can be sent to the compiler at one time. It reads them in order and then 
compiles. Note that while the compiler does default to multi-pass by default, macros (`defmacro`) 
are ALWAYS order sensitive, multi-pass or single-pass. 


#### .bc files for FFI linking

Also `--link-bitcode=` flag. 

#### Compile API

To compile kernels from a running program -- strings in, binaries and launch facts out -- use
the [Compile API](#compile-api).  It keeps compiler processes warm between compiles.





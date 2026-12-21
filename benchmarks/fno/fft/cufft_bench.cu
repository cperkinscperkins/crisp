// Endeavour 225 step 5 (NVIDIA): the cuFFT peers -- batched C2C forward FFT (plan many, out of place), and
// the FNO layer the library way: forward FFT, a kernel applying the weights (and 1/N), inverse FFT.
// Usage: cufft_bench N BATCH WARMUP ITERS [K]
#include <cufft.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include "common.h"

#define CC(x) do { cudaError_t r_ = (x); if (r_ != cudaSuccess) { std::fprintf(stderr, "CUDA %s at %d\n", cudaGetErrorString(r_), __LINE__); std::exit(2); } } while (0)
#define CF(x) do { cufftResult r_ = (x); if (r_ != CUFFT_SUCCESS) { std::fprintf(stderr, "cuFFT %d at %d\n", (int)r_, __LINE__); std::exit(2); } } while (0)

__global__ void spectral_mul(float2* t, const float2* w, long long total, int N, int K) {
  long long i = blockIdx.x * (long long)blockDim.x + threadIdx.x;
  if (i >= total) return;
  int k = (int)(i % N);
  float2 v = t[i], r = make_float2(0.f, 0.f);
  if (k < K || k >= N - K) {
    float2 c = w[k < K ? k : k - (N - 2 * K)];
    float s = 1.0f / (float)N;                                   // cuFFT's inverse is unnormalized
    r = make_float2((c.x * v.x - c.y * v.y) * s, (c.x * v.y + c.y * v.x) * s);
  }
  t[i] = r;
}

int main(int argc, char** argv) {
  const long long N = std::atoll(argv[1]), B = std::atoll(argv[2]);
  const int warmup = std::atoi(argv[3]), iters = std::atoi(argv[4]);
  const long long K = argc > 5 ? std::atoll(argv[5]) : 0, total = N * B, bytes = total * 8;
  cudaDeviceProp prop; CC(cudaGetDeviceProperties(&prop, 0));
  std::vector<float> in, out(2 * total), w; make_input(in, total); make_weights(w, K);
  float2 *xs, *tmp, *ys, *ws = nullptr;
  CC(cudaMalloc(&xs, bytes)); CC(cudaMalloc(&tmp, bytes)); CC(cudaMalloc(&ys, bytes));
  CC(cudaMemcpy(xs, in.data(), bytes, cudaMemcpyHostToDevice));
  if (K) { CC(cudaMalloc(&ws, 2 * K * 8)); CC(cudaMemcpy(ws, w.data(), 2 * K * 8, cudaMemcpyHostToDevice)); }
  cufftHandle plan; int n[1] = {(int)N};
  CF(cufftPlanMany(&plan, 1, n, nullptr, 1, (int)N, nullptr, 1, (int)N, CUFFT_C2C, (int)B));
  cudaEvent_t e0, e1; CC(cudaEventCreate(&e0)); CC(cudaEventCreate(&e1));
  std::vector<double> us;
  for (int it = 0; it < warmup + iters; it++) {
    CC(cudaEventRecord(e0));
    if (!K) CF(cufftExecC2C(plan, (cufftComplex*)xs, (cufftComplex*)ys, CUFFT_FORWARD));
    else {
      CF(cufftExecC2C(plan, (cufftComplex*)xs, (cufftComplex*)tmp, CUFFT_FORWARD));
      spectral_mul<<<(unsigned)((total + 255) / 256), 256>>>(tmp, ws, total, (int)N, (int)K);
      CF(cufftExecC2C(plan, (cufftComplex*)tmp, (cufftComplex*)ys, CUFFT_INVERSE));
    }
    CC(cudaEventRecord(e1)); CC(cudaEventSynchronize(e1));
    float ms; CC(cudaEventElapsedTime(&ms, e0, e1)); if (it >= warmup) us.push_back(ms * 1000.0);
  }
  CC(cudaMemcpy(out.data(), ys, bytes, cudaMemcpyDeviceToHost));
  double err = verify(in, out, w, N, B, K), med = median(us);
  std::printf("{\"impl\": \"%s\", \"device\": \"%s\", \"n\": %lld, \"batch\": %lld, \"median_us\": %.3f, \"gbps\": %.1f, \"max_rel_err\": %.3e}\n",
              K ? "cuFFT_FNO_3pass" : "cuFFT", prop.name, N, B, med, 2.0 * bytes / (med * 1e3), err);
  return 0;
}

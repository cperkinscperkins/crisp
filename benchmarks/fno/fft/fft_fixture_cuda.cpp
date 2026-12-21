// Endeavour 225 step 5 (NVIDIA): times a Crisp batched-FFT PTX kernel through the CUDA driver API.
// ABI (from the CUDA hoist): 0 tile shared offset (u64, 0) + 1..5 tile (byte_size, off0, str0, ext0, length);
// 6 xs + 7..11; [K > 0: 12 ws + 13..17;] then ys + its 5.  Dynamic shared memory = TILE_BYTES.
// Usage: fft_fixture_cuda PTX N W BATCH TILE_BYTES WARMUP ITERS [K]
#include <cuda.h>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include "common.h"

#define CK(x) do { CUresult r_ = (x); if (r_ != CUDA_SUCCESS) { const char* m; cuGetErrorString(r_, &m); \
  std::fprintf(stderr, "CUDA error %d (%s) at %s:%d\n", (int)r_, m, __FILE__, __LINE__); std::exit(2); } } while (0)

int main(int argc, char** argv) {
  if (argc < 8) { std::fprintf(stderr, "usage: %s PTX N W BATCH TILE_BYTES WARMUP ITERS [K]\n", argv[0]); return 1; }
  const uint64_t N = std::strtoull(argv[2], 0, 10), W = std::strtoull(argv[3], 0, 10), B = std::strtoull(argv[4], 0, 10);
  const uint64_t tile_bytes = std::strtoull(argv[5], 0, 10);
  const int warmup = std::atoi(argv[6]), iters = std::atoi(argv[7]);
  const uint64_t K = argc > 8 ? std::strtoull(argv[8], 0, 10) : 0, total = N * B, bytes = total * 8;
  std::ifstream f(argv[1]); std::stringstream ss; ss << f.rdbuf(); std::string ptx = ss.str();
  CK(cuInit(0)); CUdevice dev; CK(cuDeviceGet(&dev, 0)); char name[256]; CK(cuDeviceGetName(name, 256, dev));
  CUcontext ctx; CK(cuCtxCreate(&ctx, 0, dev));
  CUmodule mod; CK(cuModuleLoadData(&mod, ptx.c_str())); CUfunction k; CK(cuModuleGetFunction(&k, mod, "fft_batch"));
  if (tile_bytes > 48 * 1024) CK(cuFuncSetAttribute(k, CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES, (int)tile_bytes));
  std::vector<float> in, out(2 * total), w; make_input(in, total); make_weights(w, K);
  CUdeviceptr xs, ys, ws = 0; CK(cuMemAlloc(&xs, bytes)); CK(cuMemAlloc(&ys, bytes)); CK(cuMemcpyHtoD(xs, in.data(), bytes));
  if (K) { CK(cuMemAlloc(&ws, 2 * K * 8)); CK(cuMemcpyHtoD(ws, w.data(), 2 * K * 8)); }
  uint64_t t[6] = {0, N * 8, 0, 1, N, N}, x[5] = {bytes, 0, 1, total, total}, wv[5] = {2 * K * 8, 0, 1, 2 * K, 2 * K};
  std::vector<void*> p;
  for (int i = 0; i < 6; i++) p.push_back(&t[i]);
  p.push_back(&xs); for (int i = 0; i < 5; i++) p.push_back(&x[i]);
  if (K) { p.push_back(&ws); for (int i = 0; i < 5; i++) p.push_back(&wv[i]); }
  p.push_back(&ys); for (int i = 0; i < 5; i++) p.push_back(&x[i]);
  CUevent e0, e1; CK(cuEventCreate(&e0, 0)); CK(cuEventCreate(&e1, 0));
  std::vector<double> us;
  for (int it = 0; it < warmup + iters; it++) {
    CK(cuEventRecord(e0, 0));
    CK(cuLaunchKernel(k, (unsigned)B, 1, 1, (unsigned)W, 1, 1, (unsigned)tile_bytes, 0, p.data(), nullptr));
    CK(cuEventRecord(e1, 0)); CK(cuEventSynchronize(e1));
    float ms; CK(cuEventElapsedTime(&ms, e0, e1)); if (it >= warmup) us.push_back(ms * 1000.0);
  }
  CK(cuMemcpyDtoH(out.data(), ys, bytes));
  double err = verify(in, out, w, N, B, K), med = median(us);
  int regs = 0; cuFuncGetAttribute(&regs, CU_FUNC_ATTRIBUTE_NUM_REGS, k);
  std::printf("{\"impl\": \"%s\", \"device\": \"%s\", \"n\": %llu, \"batch\": %llu, \"w\": %llu, \"regs\": %d, \"median_us\": %.3f, "
              "\"gbps\": %.1f, \"max_rel_err\": %.3e}\n", K ? "Crisp_FNO_fused" : "Crisp", name, (unsigned long long)N,
              (unsigned long long)B, (unsigned long long)W, regs, med, 2.0 * bytes / (med * 1e3), err);
  return err < 1e-4 ? 0 : 3;
}

// Endeavour 226: times the Crisp FNO-1d layer (fno_spectral_in then fno_layer_out) through the CUDA driver API.
// ABI (from the CUDA hoist): each scratch tile is 6 args -- its shared offset (u64), then (byte_size, off0, str0,
// ext0, length) -- kernel 1 has one, kernel 2 has G; then every vector parameter as a pointer + those 5.
// Dynamic shared memory = N * 8 per tile.
// Usage: fno_bench_cuda K1.ptx K2.ptx [B=64] [WARMUP=20] [ITERS=100] [G=1] [K2_SCRATCH]
// G: output-channel pairs per kernel-2 workgroup (gen_layer_out.py); kernel 2's grid is B * C / (2 G).
// K2_SCRATCH: kernel 2's scratch buffers in ABI order, BYTES:LEN,... (default G tiles of N complex).
// Prints one JSON line (fno_common.h); exit 3 if verification fails.
#include <cuda.h>
#include <array>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include "fno_common.h"

#define CK(x) do { CUresult r_ = (x); if (r_ != CUDA_SUCCESS) { const char* m; cuGetErrorString(r_, &m); \
  std::fprintf(stderr, "CUDA error %d (%s) at %s:%d\n", (int)r_, m, __FILE__, __LINE__); std::exit(2); } } while (0)

using namespace fno;

// kernel 2's scratch buffers in ABI order, "BYTES:LEN,BYTES:LEN,..." (argv[7]); default: G tiles of N complex
inline std::vector<std::pair<uint64_t, uint64_t>> scratch_list(int argc, char** argv, uint64_t G) {
  std::vector<std::pair<uint64_t, uint64_t>> v;
  if (argc > 7) {
    const char* s = argv[7];
    while (*s) {
      char* e; uint64_t bytes = std::strtoull(s, &e, 10); uint64_t len = std::strtoull(e + 1, &e, 10);
      v.push_back({bytes, len}); s = (*e == ',') ? e + 1 : e;
    }
  } else for (uint64_t g = 0; g < G; g++) v.push_back({fno::N * 8, fno::N});
  return v;
}

struct Arg { CUdeviceptr ptr; uint64_t t[5]; };
static Arg vec(CUdeviceptr p, uint64_t bytes, uint64_t len) { return {p, {bytes, 0, 1, len, len}}; }

static CUfunction load(const char* path, const char* name, CUmodule& mod) {
  std::ifstream f(path); std::stringstream ss; ss << f.rdbuf(); std::string ptx = ss.str();
  if (ptx.empty()) { std::fprintf(stderr, "cannot read %s\n", path); std::exit(1); }
  CK(cuModuleLoadData(&mod, ptx.c_str())); CUfunction k; CK(cuModuleGetFunction(&k, mod, name)); return k;
}

int main(int argc, char** argv) {
  if (argc < 3) { std::fprintf(stderr, "usage: %s K1.ptx K2.ptx [B] [WARMUP] [ITERS]\n", argv[0]); return 1; }
  const uint64_t B = argc > 3 ? std::strtoull(argv[3], 0, 10) : 64;
  const int warmup = argc > 4 ? std::atoi(argv[4]) : 20, iters = argc > 5 ? std::atoi(argv[5]) : 100;
  const uint64_t G = argc > 6 ? std::strtoull(argv[6], 0, 10) : 1;
  if (G == 0 || C % (2 * G) != 0) { std::fprintf(stderr, "G must divide C / 2\n"); return 1; }
  Problem p(B);
  CK(cuInit(0)); CUdevice dev; CK(cuDeviceGet(&dev, 0)); char name[256]; CK(cuDeviceGetName(name, 256, dev));
  CUcontext ctx; CK(cuCtxCreate(&ctx, 0, dev));
  CUmodule m1, m2; CUfunction k1 = load(argv[1], "fno_spectral_in", m1), k2 = load(argv[2], "fno_layer_out", m2);

  auto up = [](const std::vector<float>& h) { CUdeviceptr d; CK(cuMemAlloc(&d, h.size() * 4)); CK(cuMemcpyHtoD(d, h.data(), h.size() * 4)); return d; };
  CUdeviceptr v = up(p.v), rs = up(p.rs), w = up(p.w), bias = up(p.bias), xs, u;
  CK(cuMemAlloc(&xs, p.xs_count() * 8)); CK(cuMemAlloc(&u, p.v.size() * 4));
  CK(cuMemsetD8(xs, 0, p.xs_count() * 8)); CK(cuMemsetD8(u, 0, p.v.size() * 4));

  auto sl = scratch_list(argc, argv, G);
  std::vector<std::array<uint64_t, 6>> tiles(sl.size());   // laid out back to back in dynamic shared memory
  uint64_t smem2 = 0;
  // each tile starts on 16 bytes: the PTX kernel ASSUMES it (Endeavour 226, as the CUDA hoist and the C API lay them out)
  for (size_t t = 0; t < sl.size(); t++) { smem2 = (smem2 + 15) / 16 * 16; tiles[t] = {smem2, sl[t].first, 0, 1, sl[t].second, sl[t].second}; smem2 += sl[t].first; }
  std::array<uint64_t, 6> tile1 = {0, N * 8, 0, 1, N, N};
  std::vector<Arg> a1 = {vec(v, p.v.size() * 4, p.v.size()), vec(xs, p.xs_count() * 8, p.xs_count())};
  std::vector<Arg> a2 = {vec(xs, p.xs_count() * 8, p.xs_count()), vec(rs, p.rs.size() * 4, p.rs.size() / 2),
                         vec(w, p.w.size() * 4, p.w.size()), vec(bias, p.bias.size() * 4, p.bias.size()),
                         vec(v, p.v.size() * 4, p.v.size()), vec(u, p.v.size() * 4, p.v.size())};
  auto params = [&](std::vector<Arg>& as, std::vector<std::array<uint64_t, 6>>& ts) {
    std::vector<void*> ps;
    for (auto& t : ts) for (int i = 0; i < 6; i++) ps.push_back(&t[i]);
    for (auto& a : as) { ps.push_back(&a.ptr); for (int i = 0; i < 5; i++) ps.push_back(&a.t[i]); }
    return ps;
  };
  std::vector<std::array<uint64_t, 6>> ts1 = {tile1};
  std::vector<void*> p1 = params(a1, ts1), p2 = params(a2, tiles);
  if (smem2 > 48 * 1024) CK(cuFuncSetAttribute(k2, CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES, (int)smem2));
  const unsigned grid = (unsigned)(B * C / 2), grid2 = (unsigned)(B * C / (2 * G)), smem = (unsigned)(N * 8);
  auto launch1 = [&] { CK(cuLaunchKernel(k1, grid, 1, 1, 128, 1, 1, smem, 0, p1.data(), nullptr)); };
  auto launch2 = [&] { CK(cuLaunchKernel(k2, grid2, 1, 1, 128, 1, 1, (unsigned)smem2, 0, p2.data(), nullptr)); };

  CUevent e0, e1; CK(cuEventCreate(&e0, 0)); CK(cuEventCreate(&e1, 0));
  auto time = [&](auto&& body) {
    std::vector<double> us;
    for (int it = 0; it < warmup + iters; it++) {
      CK(cuEventRecord(e0, 0)); body(); CK(cuEventRecord(e1, 0)); CK(cuEventSynchronize(e1));
      float ms; CK(cuEventElapsedTime(&ms, e0, e1)); if (it >= warmup) us.push_back(ms * 1000.0);
    }
    return median(us);
  };
  double t1 = time(launch1), t2 = time(launch2), tl = time([&] { launch1(); launch2(); });

  std::vector<float> hx(p.xs_count() * 2), hu(p.v.size());
  CK(cuMemcpyDtoH(hx.data(), xs, hx.size() * 4)); CK(cuMemcpyDtoH(hu.data(), u, hu.size() * 4));
  double x_rel, u_abs; verify(p, hx, hu, x_rel, u_abs);
  auto info = [](CUfunction k) {
    KernelInfo i; int r = 0, l = 0;
    cuFuncGetAttribute(&r, CU_FUNC_ATTRIBUTE_NUM_REGS, k); cuFuncGetAttribute(&l, CU_FUNC_ATTRIBUTE_LOCAL_SIZE_BYTES, k);
    i.regs = r; i.spill = l; i.simd = 32; return i;
  };
  print_result("Crisp", name, p, t1, t2, tl, x_rel, u_abs, G, info(k1), info(k2));
  return (x_rel < X_TOL && u_abs < U_TOL) ? 0 : 3;
}

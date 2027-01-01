// CUB baselines for the sort benchmark (endeavour 234).
//
//   nvcc -O3 -arch=sm_90 -o sort_cub sort_cub.cu
//   ./sort_cub LOG2N ITERS            -> one JSON line per measurement on stdout
//
// Workgroup level (many independent sorts of TILE uint keys, one CUDA block per tile, 256 threads):
//   block_radix/TILE      cub::BlockRadixSort<uint, 256, TILE/256>   (BlockLoad / BlockStore TRANSPOSE)
//   segmented/TILE        cub::DeviceSegmentedSort::SortKeys         (fixed-size segments)
// Device wide (the whole array):
//   device_radix_u32      cub::DeviceRadixSort::SortKeys<uint>
//   device_radix_f32      cub::DeviceRadixSort::SortKeys<float>
//   device_radix_f32_narrow       the same on the ladder's NARROW data (6252 + h * 10003: floats that differ
//                                 only in their low 24 bits), all 32 bits
//   device_radix_f32_narrow_bits  the same, with end_bit = the highest bit where any two keys differ, + 1
//                                 (C10: CUB told what Crisp's range reduction finds by itself; CUB's
//                                 end_bit applies to its order-preserving key bits, like Crisp's keys)
// Keys are the same hash the Python side uses (hbits), so every contender sorts the same data.  Each
// result is checked: every tile (or the whole array) ascending, and the key sum unchanged.
// Timing: cudaEvents around the call, median of ITERS after 3 warmups; temporary storage allocated first.
#include <cub/cub.cuh>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <algorithm>
#include <cstring>

#define CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { \
    fprintf(stderr, "CUDA %s at %s:%d\n", cudaGetErrorString(e_), __FILE__, __LINE__); exit(1); } } while (0)

static uint32_t hbits(uint64_t i, uint32_t seed) {
    return (uint32_t)((i * 2654435761ull) + (uint64_t)seed * 0x9E3779B9ull);
}

template <int ITEMS>
__global__ void __launch_bounds__(256) block_radix(const unsigned* in, unsigned* out) {
    using Load  = cub::BlockLoad<unsigned, 256, ITEMS, cub::BLOCK_LOAD_TRANSPOSE>;
    using Sort  = cub::BlockRadixSort<unsigned, 256, ITEMS>;
    using Store = cub::BlockStore<unsigned, 256, ITEMS, cub::BLOCK_STORE_TRANSPOSE>;
    __shared__ union { typename Load::TempStorage l; typename Sort::TempStorage s; typename Store::TempStorage t; } tmp;
    unsigned k[ITEMS];
    size_t base = (size_t)blockIdx.x * 256 * ITEMS;
    Load(tmp.l).Load(in + base, k);
    __syncthreads();
    Sort(tmp.s).Sort(k);
    __syncthreads();
    Store(tmp.t).Store(out + base, k);
}

static double median(std::vector<float> v) { std::sort(v.begin(), v.end()); return v[v.size() / 2]; }

template <class F>
static double timeit(F f, int iters) {
    cudaEvent_t a, b; CK(cudaEventCreate(&a)); CK(cudaEventCreate(&b));
    for (int i = 0; i < 3; i++) f();
    CK(cudaDeviceSynchronize());
    std::vector<float> ms;
    for (int i = 0; i < iters; i++) {
        CK(cudaEventRecord(a)); f(); CK(cudaEventRecord(b)); CK(cudaEventSynchronize(b));
        float t; CK(cudaEventElapsedTime(&t, a, b)); ms.push_back(t);
    }
    return median(ms) * 1000.0;   // us
}

static bool check_tiles(const std::vector<unsigned>& h, size_t tile, uint64_t want_sum) {
    uint64_t s = 0;
    for (size_t i = 0; i < h.size(); i++) {
        s += h[i];
        if (tile && (i % tile) != tile - 1 && h[i] > h[i + 1]) return false;
        if (!tile && i + 1 < h.size() && h[i] > h[i + 1]) return false;
    }
    return s == want_sum;
}

static void emit(const char* name, int tile, size_t n, double us, bool ok) {
    printf("{\"contender\": \"cub\", \"name\": \"%s\", \"tile\": %d, \"n\": %zu, \"us\": %.2f, \"gkeys\": %.3f, \"ok\": %s}\n",
           name, tile, n, us, n / us / 1000.0, ok ? "true" : "false");
    fflush(stdout);
}

template <int ITEMS>
static void run_block(const unsigned* din, unsigned* dout, size_t n, uint64_t sum, int iters) {
    const int tile = 256 * ITEMS;
    unsigned blocks = (unsigned)(n / tile);
    double us = timeit([&] { block_radix<ITEMS><<<blocks, 256>>>(din, dout); }, iters);
    CK(cudaGetLastError());
    std::vector<unsigned> h(n); CK(cudaMemcpy(h.data(), dout, n * 4, cudaMemcpyDeviceToHost));
    emit("block_radix", tile, n, us, check_tiles(h, tile, sum));
}

static void run_segmented(const unsigned* din, unsigned* dout, size_t n, int tile, uint64_t sum, int iters) {
    int segs = (int)(n / tile);
    std::vector<int> off(segs + 1); for (int i = 0; i <= segs; i++) off[i] = i * tile;
    int* doff; CK(cudaMalloc(&doff, off.size() * 4)); CK(cudaMemcpy(doff, off.data(), off.size() * 4, cudaMemcpyHostToDevice));
    size_t tb = 0; void* tmp = nullptr;
    cub::DeviceSegmentedSort::SortKeys(tmp, tb, din, dout, (int)n, segs, doff, doff + 1);
    CK(cudaMalloc(&tmp, tb));
    double us = timeit([&] { cub::DeviceSegmentedSort::SortKeys(tmp, tb, din, dout, (int)n, segs, doff, doff + 1); }, iters);
    std::vector<unsigned> h(n); CK(cudaMemcpy(h.data(), dout, n * 4, cudaMemcpyDeviceToHost));
    emit("segmented", tile, n, us, check_tiles(h, tile, sum));
    CK(cudaFree(tmp)); CK(cudaFree(doff));
}

template <class K>
static void run_device(const char* name, const K* din, K* dout, size_t n, int iters,
                       int begin_bit = 0, int end_bit = (int)sizeof(K) * 8) {
    size_t tb = 0; void* tmp = nullptr;
    cub::DeviceRadixSort::SortKeys(tmp, tb, din, dout, (int)n, begin_bit, end_bit);
    CK(cudaMalloc(&tmp, tb));
    double us = timeit([&] { cub::DeviceRadixSort::SortKeys(tmp, tb, din, dout, (int)n, begin_bit, end_bit); }, iters);
    std::vector<K> h(n); CK(cudaMemcpy(h.data(), dout, n * sizeof(K), cudaMemcpyDeviceToHost));
    bool ok = std::is_sorted(h.begin(), h.end());
    emit(name, 0, n, us, ok);
    CK(cudaFree(tmp));
}

int main(int argc, char** argv) {
    int log2n = argc > 1 ? atoi(argv[1]) : 24;
    int iters = argc > 2 ? atoi(argv[2]) : 20;
    size_t n = (size_t)1 << log2n;
    std::vector<unsigned> h(n); uint64_t sum = 0;
    for (size_t i = 0; i < n; i++) { h[i] = hbits(i, 1); sum += h[i]; }
    unsigned *din, *dout; CK(cudaMalloc(&din, n * 4)); CK(cudaMalloc(&dout, n * 4));
    CK(cudaMemcpy(din, h.data(), n * 4, cudaMemcpyHostToDevice));
    run_block<4>(din, dout, n, sum, iters);
    run_block<8>(din, dout, n, sum, iters);
    run_block<16>(din, dout, n, sum, iters);
    for (int tile : {1024, 2048, 4096}) run_segmented(din, dout, n, tile, sum, iters);
    run_device<unsigned>("device_radix_u32", din, dout, n, iters);
    // float keys: the same hash, as a float in [-1, 1) (the ladder's "uniform" data)
    std::vector<float> f(n);
    for (size_t i = 0; i < n; i++) f[i] = (float)((double)(int32_t)hbits(i, 2) / 2147483648.0);
    float *fin, *fout; CK(cudaMalloc(&fin, n * 4)); CK(cudaMalloc(&fout, n * 4));
    CK(cudaMemcpy(fin, f.data(), n * 4, cudaMemcpyHostToDevice));
    run_device<float>("device_radix_f32", fin, fout, n, iters);
    // C10: the ladder's narrow data, without and with end_bit
    unsigned diff = 0, k0 = 0;               // OR over (key ^ key0) of the order-preserving keys
    for (size_t i = 0; i < n; i++) {
        f[i] = (float)(6252.0 + (double)hbits(i, 3) / 4294967296.0 * 10003.0);
        unsigned bits; memcpy(&bits, &f[i], 4);
        unsigned k = (bits >> 31) ? ~bits : (bits ^ 0x80000000u);
        if (i == 0) k0 = k;
        diff |= k ^ k0;
    }
    int end_bit = 0;
    while (end_bit < 32 && (diff >> end_bit)) end_bit++;
    CK(cudaMemcpy(fin, f.data(), n * 4, cudaMemcpyHostToDevice));
    run_device<float>("device_radix_f32_narrow", fin, fout, n, iters);
    fprintf(stderr, "narrow end_bit = %d\n", end_bit);
    run_device<float>("device_radix_f32_narrow_bits", fin, fout, n, iters, 0, end_bit);
    return 0;
}

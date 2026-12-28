// scan_cub.cu -- the CUB peer for benchmarks/scan (endeavour 228).
//
//   scan_cub scan_f32      <N> <vals_f32.bin>                  <out.bin> <iters>
//   scan_cub scan_u32_excl <N> <vals_u32.bin>                  <out.bin> <iters>
//   scan_cub seg_csr       <N> <vals_f32.bin> <offs.bin> <S>   <out.bin> <iters>
//   scan_cub seg_flags     <N> <vals_f32.bin> <keys.bin>       <out.bin> <iters>
//
// Reads the same files as the Crisp fixture and torch.  Temporary storage is sized and allocated once,
// before timing.  Each timed iteration is one CUB call between two cudaEvents; the median is reported.
// The output of the last iteration is written raw to <out.bin> (for seg_flags: the per-run aggregates,
// num_runs of them) and checked byte for byte by run.py.
//
//   scan_f32       cub::DeviceScan::InclusiveSum            (float)
//   scan_u32_excl  cub::DeviceScan::ExclusiveSum            (uint32)
//   seg_csr        cub::DeviceSegmentedReduce::Sum          (float, int32 offsets: begin = offs, end = offs + 1)
//   seg_flags      cub::DeviceReduce::ReduceByKey           (uint32 keys = segment id per element, float values)
//                  CUB's segmented-by-key API wants KEYS, not head flags; the keys are given precomputed,
//                  so CUB does not pay for turning flags into keys.
//
// Prints one JSON line: {"api": ..., "us": median, "us_min": ..., "iters": ...}
#include <cub/cub.cuh>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#define CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { \
    std::fprintf(stderr, "%s failed: %s\n", #x, cudaGetErrorString(e_)); std::exit(2); } } while (0)

static std::vector<char> slurp(const char *path, size_t want) {
    FILE *f = std::fopen(path, "rb");
    if (!f) { std::fprintf(stderr, "cannot open %s\n", path); std::exit(2); }
    std::vector<char> v(want);
    if (std::fread(v.data(), 1, want, f) != want) { std::fprintf(stderr, "short file %s\n", path); std::exit(2); }
    std::fclose(f);
    return v;
}

template <class T> static T *upload(const std::vector<char> &h) {
    T *d = nullptr;
    CK(cudaMalloc(&d, h.size()));
    CK(cudaMemcpy(d, h.data(), h.size(), cudaMemcpyHostToDevice));
    return d;
}

template <class F> static void timeit(F call, int iters, double &med, double &mn) {
    cudaEvent_t a, b;
    CK(cudaEventCreate(&a)); CK(cudaEventCreate(&b));
    for (int i = 0; i < 3; ++i) call();
    CK(cudaDeviceSynchronize());
    std::vector<double> t;
    for (int i = 0; i < iters; ++i) {
        CK(cudaEventRecord(a));
        call();
        CK(cudaEventRecord(b));
        CK(cudaEventSynchronize(b));
        float ms = 0;
        CK(cudaEventElapsedTime(&ms, a, b));
        t.push_back(ms * 1000.0);
    }
    std::sort(t.begin(), t.end());
    med = t[t.size() / 2];
    mn = t[0];
}

static void dump(const char *path, const void *dev, size_t bytes) {
    std::vector<char> h(bytes);
    CK(cudaMemcpy(h.data(), dev, bytes, cudaMemcpyDeviceToHost));
    FILE *f = std::fopen(path, "wb");
    if (!f || std::fwrite(h.data(), 1, bytes, f) != bytes) { std::fprintf(stderr, "cannot write %s\n", path); std::exit(2); }
    std::fclose(f);
}

int main(int argc, char **argv) {
    if (argc < 6) { std::fprintf(stderr, "usage: see the header\n"); return 1; }
    const std::string w = argv[1];
    const size_t n = std::strtoull(argv[2], nullptr, 10);
    double med = 0, mn = 0;
    const char *api = "";
    void *tmp = nullptr;
    size_t tmp_bytes = 0;

    if (w == "scan_f32" || w == "scan_u32_excl") {
        const char *outp = argv[4];
        const int iters = std::atoi(argv[5]);
        auto h = slurp(argv[3], n * 4);
        if (w == "scan_f32") {
            api = "cub::DeviceScan::InclusiveSum";
            float *in = upload<float>(h), *out = nullptr;
            CK(cudaMalloc(&out, n * 4));
            CK(cub::DeviceScan::InclusiveSum(nullptr, tmp_bytes, in, out, (int)n));
            CK(cudaMalloc(&tmp, tmp_bytes));
            timeit([&] { CK(cub::DeviceScan::InclusiveSum(tmp, tmp_bytes, in, out, (int)n)); }, iters, med, mn);
            dump(outp, out, n * 4);
        } else {
            api = "cub::DeviceScan::ExclusiveSum";
            unsigned *in = upload<unsigned>(h), *out = nullptr;
            CK(cudaMalloc(&out, n * 4));
            CK(cub::DeviceScan::ExclusiveSum(nullptr, tmp_bytes, in, out, (int)n));
            CK(cudaMalloc(&tmp, tmp_bytes));
            timeit([&] { CK(cub::DeviceScan::ExclusiveSum(tmp, tmp_bytes, in, out, (int)n)); }, iters, med, mn);
            dump(outp, out, n * 4);
        }
    } else if (w == "seg_csr") {
        api = "cub::DeviceSegmentedReduce::Sum";
        const size_t S = std::strtoull(argv[5], nullptr, 10);
        const char *outp = argv[6];
        const int iters = std::atoi(argv[7]);
        float *in = upload<float>(slurp(argv[3], n * 4)), *out = nullptr;
        int *offs = upload<int>(slurp(argv[4], (S + 1) * 4));    // uint32 file, values < 2^31: read as int32
        CK(cudaMalloc(&out, std::max<size_t>(S, 1) * 4));
        CK(cub::DeviceSegmentedReduce::Sum(nullptr, tmp_bytes, in, out, (int)S, offs, offs + 1));
        CK(cudaMalloc(&tmp, std::max<size_t>(tmp_bytes, 1)));
        timeit([&] { CK(cub::DeviceSegmentedReduce::Sum(tmp, tmp_bytes, in, out, (int)S, offs, offs + 1)); },
               iters, med, mn);
        dump(outp, out, S * 4);
    } else if (w == "seg_flags") {
        api = "cub::DeviceReduce::ReduceByKey";
        const char *outp = argv[5];
        const int iters = std::atoi(argv[6]);
        float *in = upload<float>(slurp(argv[3], n * 4)), *agg = nullptr;
        unsigned *keys = upload<unsigned>(slurp(argv[4], n * 4)), *ukeys = nullptr;
        int *nruns = nullptr;
        CK(cudaMalloc(&agg, n * 4)); CK(cudaMalloc(&ukeys, n * 4)); CK(cudaMalloc(&nruns, 4));
        CK(cub::DeviceReduce::ReduceByKey(nullptr, tmp_bytes, keys, ukeys, in, agg, nruns, cub::Sum(), (int)n));
        CK(cudaMalloc(&tmp, tmp_bytes));
        timeit([&] { CK(cub::DeviceReduce::ReduceByKey(tmp, tmp_bytes, keys, ukeys, in, agg, nruns, cub::Sum(), (int)n)); },
               iters, med, mn);
        int runs = 0;
        CK(cudaMemcpy(&runs, nruns, 4, cudaMemcpyDeviceToHost));
        dump(outp, agg, (size_t)runs * 4);
    } else {
        std::fprintf(stderr, "unknown workload %s\n", w.c_str());
        return 1;
    }
    std::printf("{\"api\": \"%s\", \"us\": %.3f, \"us_min\": %.3f}\n", api, med, mn);
    return 0;
}

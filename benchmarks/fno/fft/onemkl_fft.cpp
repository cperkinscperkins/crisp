// Endeavour 225 step 5: the oneMKL peer -- batched single-precision C2C forward DFT, out of place,
// USM, the same shapes and input as the Crisp fixture.  Timed with SYCL profiling events (device time).
// Usage: onemkl_fft N BATCH WARMUP ITERS
#include <sycl/sycl.hpp>
#include <oneapi/mkl/dft.hpp>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <complex>
#include <cstdio>
#include <vector>

int main(int argc, char** argv) {
  const int64_t N = std::atoll(argv[1]), B = std::atoll(argv[2]);
  const int warmup = std::atoi(argv[3]), iters = std::atoi(argv[4]);
  const int64_t total = N * B;
  sycl::queue q{sycl::gpu_selector_v, sycl::property::queue::enable_profiling{}};
  std::vector<std::complex<float>> host(total), out(total);
  for (int64_t i = 0; i < total; i++) {
    uint32_t a = (uint32_t)(i * 2654435761u + 12345u), b = (uint32_t)(i * 2246822519u + 777u);
    host[i] = {(float)((a >> 8) & 0xFFFF) / 32768.0f - 1.0f, (float)((b >> 8) & 0xFFFF) / 32768.0f - 1.0f};
  }
  auto* xs = sycl::malloc_device<std::complex<float>>(total, q);
  auto* ys = sycl::malloc_device<std::complex<float>>(total, q);
  q.memcpy(xs, host.data(), total * sizeof(host[0])).wait();

  namespace dft = oneapi::mkl::dft;
  dft::descriptor<dft::precision::SINGLE, dft::domain::COMPLEX> desc(N);
  desc.set_value(dft::config_param::NUMBER_OF_TRANSFORMS, B);
  desc.set_value(dft::config_param::FWD_DISTANCE, N);
  desc.set_value(dft::config_param::BWD_DISTANCE, N);
  desc.set_value(dft::config_param::PLACEMENT, dft::config_value::NOT_INPLACE);
  desc.commit(q);

  std::vector<double> us;
  for (int it = 0; it < warmup + iters; it++) {
    sycl::event e = dft::compute_forward(desc, xs, ys);
    e.wait();
    // the DFT may enqueue several kernels; take this event's span plus anything it waited for
    double t = (e.get_profiling_info<sycl::info::event_profiling::command_end>() -
                e.get_profiling_info<sycl::info::event_profiling::command_start>()) / 1000.0;
    if (it >= warmup) us.push_back(t);
  }
  // wall-clock median as a cross-check (covers multi-kernel plans the single event may not span)
  std::vector<double> wall;
  for (int it = 0; it < iters; it++) {
    auto t0 = std::chrono::high_resolution_clock::now();
    dft::compute_forward(desc, xs, ys).wait();
    auto t1 = std::chrono::high_resolution_clock::now();
    wall.push_back(std::chrono::duration<double, std::micro>(t1 - t0).count());
  }
  q.memcpy(out.data(), ys, total * sizeof(out[0])).wait();
  double max_rel = 0;
  const int64_t samples[4] = {0, B / 3, (2 * B) / 3, B - 1};
  for (int64_t s : samples) {
    double err = 0, norm = 0;
    for (int64_t k = 0; k < N; k++) {
      std::complex<double> acc = 0;
      for (int64_t n = 0; n < N; n++)
        acc += std::complex<double>(host[s * N + n]) * std::polar(1.0, -2.0 * M_PI * (double)((n * k) % N) / (double)N);
      err = std::max(err, std::abs(std::complex<double>(out[s * N + k]) - acc));
      norm = std::max(norm, std::abs(acc));
    }
    max_rel = std::max(max_rel, err / norm);
  }
  std::sort(us.begin(), us.end()); std::sort(wall.begin(), wall.end());
  double med = us[us.size() / 2], wmed = wall[wall.size() / 2];
  double flops = 5.0 * N * std::log2((double)N) * B, bytes = 2.0 * total * 8;
  std::printf("{\"impl\": \"oneMKL\", \"device\": \"%s\", \"n\": %lld, \"batch\": %lld, \"median_us\": %.3f, \"min_us\": %.3f, "
              "\"wall_median_us\": %.3f, \"gflops\": %.1f, \"gbps\": %.1f, \"max_rel_err\": %.3e}\n",
              q.get_device().get_info<sycl::info::device::name>().c_str(), (long long)N, (long long)B, med, us.front(),
              wmed, flops / (med * 1e3), bytes / (med * 1e3), max_rel);
  sycl::free(xs, q); sycl::free(ys, q);
  return 0;
}

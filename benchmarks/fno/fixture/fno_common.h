// Endeavour 226: shared problem, fill, reference and verification for the FNO-1d layer benchmark.
// The layer (Li et al., FNO-1d), at the Burgers shape N = 1024 points, C = 64 channels, M = 16 modes:
//   X[b, i, k] = rfft(v[b, i])[k]                       k < M          (kernel 1, fno_spectral_in)
//   Y[b, o, k] = sum_i R[i, o, k] X[b, i, k]
//   u[b, o, n] = GELU( sum_i W[o, i] v[b, i, n] + bias[o] + irfft(Y[b, o])[n] )   (kernel 2, fno_layer_out)
// Layouts (row-major, complex interleaved re, im):
//   v, u [b, c, n] at (b C + c) N + n;  X [b, i, k] at (b C + i) M + k;  R [i, o, k] at (i C + o) M + k;
//   W [o, i] at o C + i;  bias [o].
// Every implementation (the Crisp fixtures, the PyTorch baseline) fills from the same hash and is checked
// against the same double-precision reference on 4 samples.
#pragma once
#include <algorithm>
#include <cmath>
#include <complex>
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace fno {

constexpr uint64_t N = 1024, C = 64, M = 16;

// deterministic value in [-1, 1) from an index and a stream
inline float hash01(uint64_t i, uint32_t stream) {
  uint32_t a = (uint32_t)(i * 2654435761u + stream * 2246822519u + 12345u);
  a ^= a >> 15; a *= 2246822519u; a ^= a >> 13;
  return (float)((a >> 8) & 0xFFFF) / 32768.0f - 1.0f;
}

struct Problem {
  uint64_t B;
  std::vector<float> v, rs, w, bias;   // rs interleaved: 2 * C * C * M floats
  explicit Problem(uint64_t b) : B(b) {
    v.resize(B * C * N); rs.resize(2 * C * C * M); w.resize(C * C); bias.resize(C);
    for (uint64_t i = 0; i < v.size(); i++) v[i] = hash01(i, 1);
    for (uint64_t i = 0; i < rs.size(); i++) rs[i] = hash01(i, 2) * 0.5f;     // irfft(Y) ~ 0.3 rms, the size of W v
    for (uint64_t i = 0; i < w.size(); i++) w[i] = hash01(i, 3) * 0.125f;
    for (uint64_t i = 0; i < bias.size(); i++) bias[i] = hash01(i, 4) * 0.5f;
  }
  uint64_t xs_count() const { return B * C * M; }   // complex elements
  // minimal DRAM traffic of each kernel: every input read once, every output written once
  double bytes_k1() const { return 4.0 * B * C * N + 8.0 * B * C * M; }
  double bytes_k2() const { return 8.0 * B * C * M + 8.0 * C * C * M + 4.0 * C * C + 4.0 * C + 8.0 * B * C * N; }
};

// the reference for one sample s: X (C x M complex) and u (C x N)
inline void reference(const Problem& p, uint64_t s, std::vector<std::complex<double>>& X, std::vector<double>& u) {
  std::vector<double> cs(N), sn(N);
  for (uint64_t m = 0; m < N; m++) { cs[m] = std::cos(2.0 * M_PI * m / N); sn[m] = std::sin(2.0 * M_PI * m / N); }
  X.assign(C * M, 0.0); u.assign(C * N, 0.0);
  for (uint64_t i = 0; i < C; i++)
    for (uint64_t k = 0; k < M; k++) {
      double re = 0, im = 0;
      for (uint64_t n = 0; n < N; n++) {
        double x = p.v[(s * C + i) * N + n]; uint64_t m = (n * k) % N;
        re += x * cs[m]; im -= x * sn[m];
      }
      X[i * M + k] = {re, im};
    }
  for (uint64_t o = 0; o < C; o++) {
    std::vector<std::complex<double>> Y(M, 0.0);
    for (uint64_t k = 0; k < M; k++)
      for (uint64_t i = 0; i < C; i++) {
        uint64_t r = (i * C + o) * M + k;
        Y[k] += std::complex<double>(p.rs[2 * r], p.rs[2 * r + 1]) * X[i * M + k];
      }
    for (uint64_t n = 0; n < N; n++) {
      double y = Y[0].real();
      for (uint64_t k = 1; k < M; k++) { uint64_t m = (n * k) % N; y += 2.0 * (Y[k].real() * cs[m] - Y[k].imag() * sn[m]); }
      double pre = p.bias[o] + y / N;
      for (uint64_t i = 0; i < C; i++) pre += (double)p.w[o * C + i] * p.v[(s * C + i) * N + n];
      u[o * N + n] = 0.5 * pre * (1.0 + std::erf(pre / std::sqrt(2.0)));
    }
  }
}

// checks 4 samples: X by max|err| / max|X| (relative), u by max|err| (absolute; |u| is O(1))
inline void verify(const Problem& p, const std::vector<float>& xs, const std::vector<float>& u,
                   double& x_rel, double& u_abs) {
  x_rel = 0; u_abs = 0;
  const uint64_t samples[4] = {0, p.B / 3, (2 * p.B) / 3, p.B - 1};
  std::vector<std::complex<double>> X; std::vector<double> ur;
  for (uint64_t s : samples) {
    reference(p, s, X, ur);
    double err = 0, norm = 0;
    for (uint64_t j = 0; j < C * M; j++) {
      std::complex<double> got(xs[2 * (s * C * M + j)], xs[2 * (s * C * M + j) + 1]);
      err = std::max(err, std::abs(got - X[j])); norm = std::max(norm, std::abs(X[j]));
    }
    x_rel = std::max(x_rel, err / norm);
    for (uint64_t j = 0; j < C * N; j++) u_abs = std::max(u_abs, std::fabs((double)u[s * C * N + j] - ur[j]));
  }
}

inline double median(std::vector<double> v) { std::sort(v.begin(), v.end()); return v[v.size() / 2]; }

// per-kernel compile facts, printed with every result: CUDA registers / local (spill) bytes; L0 spill /
// private bytes and the SIMD width the driver chose.  -1 = not reported by this runtime.
struct KernelInfo { long regs = -1, spill = -1, priv = -1, simd = -1; };
inline std::string kinfo_json(const char* tag, const KernelInfo& k) {
  char b[200];
  std::snprintf(b, sizeof b, ", \"%s_regs\": %ld, \"%s_spill\": %ld, \"%s_private\": %ld, \"%s_simd\": %ld",
                tag, k.regs, tag, k.spill, tag, k.priv, tag, k.simd);
  return b;
}

inline void print_result(const char* impl, const char* device, const Problem& p, double k1_us, double k2_us,
                         double layer_us, double x_rel, double u_abs, uint64_t G = 1,
                         const KernelInfo& i1 = {}, const KernelInfo& i2 = {}) {
  std::printf("{\"impl\": \"%s\", \"device\": \"%s\", \"n\": %llu, \"c\": %llu, \"m\": %llu, \"batch\": %llu, "
              "\"k1_us\": %.3f, \"k2_us\": %.3f, \"layer_us\": %.3f, \"k1_gbps\": %.1f, \"k2_gbps\": %.1f, "
              "\"x_max_rel_err\": %.3e, \"u_max_abs_err\": %.3e, \"g\": %llu%s%s}\n",
              impl, device, (unsigned long long)N, (unsigned long long)C, (unsigned long long)M, (unsigned long long)p.B,
              k1_us, k2_us, layer_us, p.bytes_k1() / (k1_us * 1e3), p.bytes_k2() / (k2_us * 1e3), x_rel, u_abs,
              (unsigned long long)G, kinfo_json("k1", i1).c_str(), kinfo_json("k2", i2).c_str());
}

constexpr double X_TOL = 1e-5, U_TOL = 1e-4;

}  // namespace fno

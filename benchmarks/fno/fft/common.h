// Endeavour 225 step 5 (NVIDIA): shared input, weights and verification for every implementation.
#pragma once
#include <algorithm>
#include <cmath>
#include <complex>
#include <cstdint>
#include <vector>

inline void make_input(std::vector<float>& h, uint64_t total) {           // interleaved re, im
  h.resize(2 * total);
  for (uint64_t i = 0; i < total; i++) {
    uint32_t a = (uint32_t)(i * 2654435761u + 12345u), b = (uint32_t)(i * 2246822519u + 777u);
    h[2 * i] = (float)((a >> 8) & 0xFFFF) / 32768.0f - 1.0f;
    h[2 * i + 1] = (float)((b >> 8) & 0xFFFF) / 32768.0f - 1.0f;
  }
}
inline void make_weights(std::vector<float>& w, uint64_t K) {             // 2K interleaved weights
  w.resize(4 * K);
  for (uint64_t m = 0; m < 2 * K; m++) { w[2 * m] = 1.0f + m / 32.0f; w[2 * m + 1] = 0.5f - m / 64.0f; }
}
// max over 4 sample transforms of max|got - ref| / max|ref|; K == 0: plain forward FFT, else the FNO layer
inline double verify(const std::vector<float>& in, const std::vector<float>& out, const std::vector<float>& w,
                     uint64_t N, uint64_t B, uint64_t K) {
  double worst = 0;
  const uint64_t samples[4] = {0, B / 3, (2 * B) / 3, B - 1};
  for (uint64_t s : samples) {
    std::vector<std::complex<double>> X(N), ref(N);
    for (uint64_t k = 0; k < N; k++) {
      std::complex<double> acc = 0;
      for (uint64_t n = 0; n < N; n++)
        acc += std::complex<double>(in[2 * (s * N + n)], in[2 * (s * N + n) + 1]) *
               std::polar(1.0, -2.0 * M_PI * (double)((n * k) % N) / (double)N);
      X[k] = acc;
    }
    if (K == 0) ref = X;
    else {
      std::vector<std::complex<double>> Y(N, 0.0);
      for (uint64_t k = 0; k < N; k++) {
        if (k < K) Y[k] = X[k] * std::complex<double>(w[2 * k], w[2 * k + 1]);
        else if (k >= N - K) { uint64_t m = k - (N - 2 * K); Y[k] = X[k] * std::complex<double>(w[2 * m], w[2 * m + 1]); }
      }
      for (uint64_t j = 0; j < N; j++) {
        std::complex<double> acc = 0;
        for (uint64_t k = 0; k < N; k++) acc += Y[k] * std::polar(1.0, 2.0 * M_PI * (double)((j * k) % N) / (double)N);
        ref[j] = acc / (double)N;
      }
    }
    double err = 0, norm = 0;
    for (uint64_t k = 0; k < N; k++) {
      std::complex<double> got(out[2 * (s * N + k)], out[2 * (s * N + k) + 1]);
      err = std::max(err, std::abs(got - ref[k])); norm = std::max(norm, std::abs(ref[k]));
    }
    worst = std::max(worst, err / norm);
  }
  return worst;
}
inline double median(std::vector<double> v) { std::sort(v.begin(), v.end()); return v[v.size() / 2]; }

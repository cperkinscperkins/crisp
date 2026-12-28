# Scan and segmented-reduction benchmark (endeavour 228)

Crisp's `scan-vec`, `reduce-segments` (each `:strategy`) and `reduce-segments-by-flags`, timed against
the peers on the same GPU, over the same data files.  This suite is run by hand, like the FNO suite.
The latest results are summarised in [../REPORT-scan.md](../REPORT-scan.md); each run's tables are in
`results/<device>-<date>/summary.md`.
- **NVIDIA:** CUB (`DeviceScan`, `DeviceSegmentedReduce`, `DeviceReduce::ReduceByKey`), plus PyTorch
  (`cumsum`, `segment_reduce`, `index_add_`) and torch_scatter (`segment_csr`, `segment_coo`).
- **Intel:** Crisp only, for now.

```
python benchmarks/scan/run.py --platform nvidia --log2n 20,24      # needs nvcc, torch (+ torch_scatter)
python benchmarks/scan/run.py --platform intel  --log2n 20,24      # Crisp on Level Zero
```

- **Workloads:** inclusive float scan, exclusive uint scan, CSR segment sums and flag-marked segment
  sums.  The segment workloads use five length distributions: uniform 1 / 32 / 1000, power law, and one
  giant segment among 3-element ones.
- **Checking:** every number comes from an output that matched the host reference byte for byte.  The
  float values are 0 or 1, so every sum is exact in any order.
- **Timing:** the median kernel time.
- **Crisp's sweep:** Crisp runs over a list of group counts, and the summary names the winning
  `variant@groups`.
- **Output:** `out/<platform>/results.jsonl` (one line per measurement) and `summary.md`.
- **The fixtures** are generated from the reduction suite's (`fixture/make_fixtures.py`), adding
  file-backed inputs and raw readbacks.

Full description: the docstring of `run.py`.

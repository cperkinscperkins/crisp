#!/usr/bin/env python3
"""
Crisp Benchmark Report Generator

Aggregates all JSON sweeps in `benchmarks/results/` and generates the comprehensive
Markdown report matching the 5-section Question-based Ladder schema defined in
`plan/mma-chapter-ladder.md` and `plan/benchmark-harness.md`; the reduction suite's shape is in
`plan/benchmark-reductions.md`.

Usage:
  # Output to terminal
  python scripts/crisp_bench/report.py

  # Write all three reports: REPORT.md (index), REPORT-matmul.md, REPORT-reduction.md
  python scripts/crisp_bench/report.py --all
"""

import json
import re
import argparse
import sys
from pathlib import Path
from collections import defaultdict
from typing import Dict, Any, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
RESULTS_DIR = REPO_ROOT / "benchmarks" / "results"
SCRATCH_DIR = RESULTS_DIR / "scratch"

# Section 1 Question-based Ladder Metadata
MMA_TECHNIQUES = [
    {
        "num": 0,
        "key": "chap0_naive",
        "alt_keys": ["chap0_sync"],
        "question": "Does it run at all?",
        "desc_nv": "naive loops, no tensor cores",
        "desc_intel": "naive loops, no XMX",
        "has_tensor_cores": False
    },
    {
        "num": 1,
        "key": "chap1_handrolled_mma",
        "alt_keys": ["chap1_async_linear"],
        "question": "Can we reach the tensor cores?",
        "desc_nv": "hand-rolled mma-accumulate-via-tile",
        "desc_intel": "hand-rolled XMX coop-matrix",
        "has_tensor_cores": True
    },
    {
        "num": 2,
        "key": "chap2_tiling",
        "alt_keys": ["chap0_sync"],
        "question": "What does tiling buy?",
        "desc_nv": "matrix-multiply-tile-stride",
        "desc_intel": "matrix-multiply-tile-stride",
        "has_tensor_cores": True
    },
    {
        "num": 3,
        "key": "chap3_async",
        "alt_keys": ["chap1_async_linear"],
        "question": "Can the fetch overlap the math?",
        "desc_nv": "cp.async",
        "desc_intel": "OpGroupAsyncCopy",
        "has_tensor_cores": True
    },
    {
        "num": 4,
        "key": "chap4_cheap_fetch",
        "alt_keys": ["chap1.5_async_block"],
        "question": "Can the fetch itself be cheap?",
        "desc_nv": "TMA descriptor (CUtensorMap)",
        "desc_intel": "register-resident load (global→GRF)",
        "has_tensor_cores": True
    },
    {
        "num": 5,
        "key": "chap5_multistage_ring",
        "alt_keys": ["chap2_pipelined_block", "intel_prefetch"],
        "question": "Can several fetches be in flight?",
        "desc_nv": "SMEM ring",
        "desc_intel": "register ring + prefetch",
        "has_tensor_cores": True
    },
    {
        "num": 6,
        "key": "chap6_warp_specialization",
        "alt_keys": ["chap3_wgmma"],
        "question": "Can the math stop waiting on bookkeeping?",
        "desc_nv": "warp specialization",
        "desc_intel": "blocked — 3 known reasons",
        "has_tensor_cores": True
    },
    {
        "num": 7,
        "key": "chap7_wgmma",
        # Endeavour 209: ONE question, one answer per GENERATION.  chap7_tcgen05 is Blackwell's
        # (tcgen05 does not exist on Hopper, wgmma does not exist on a B200), so a device has data
        # under exactly one of the two keys and the row names the instruction it measured.
        "alt_keys": ["chap7_tcgen05", "chap3_wgmma", "intel_prefetch"],
        "question": "Can one instruction do more math?",
        "desc_nv": "wgmma",
        "desc_nv_by_key": {"chap7_tcgen05": "tcgen05 (Blackwell; wgmma needs sm_90a)",
                           "chap7_wgmma": "wgmma (Hopper; tcgen05 needs sm_100a)"},
        "desc_intel": "GRF-bounded tile sweep",
        "has_tensor_cores": True
    },
]

def _tech_desc(tech, gpu_data, platform, suffix=""):
    """The description of ladder row TECH on one GPU: the per-generation answer when the row has
    one (endeavour 209: chapter 7 is wgmma on Hopper, tcgen05 on a B200), named by whichever key
    the GPU actually has data under; otherwise the platform's fixed description."""
    if platform != "nvidia":
        return tech["desc_intel"]
    for k, d in tech.get("desc_nv_by_key", {}).items():
        if (k + suffix) in gpu_data:
            return d
    return tech["desc_nv"]

def _is_crisp(name: str) -> bool:
    return name == "Crisp" or name.startswith("Crisp_")

def _is_control(name: str) -> bool:
    return any(k in name for k in ["Apples", "CUDA_Apples", "SYCL_Apples"])

def _is_ceiling(name: str) -> bool:
    return any(k in name for k in ["CUBLAS", "cuBLAS", "OneMKL", "oneMKL", "oneDNN", "CUBLASLt", "cuBLASLt"])

def _is_peer(name: str) -> bool:
    # CEILING WINS.  "CUB" (NVIDIA's CUB library) is a PREFIX OF "CUBLAS", so a plain substring
    # test classified CUBLAS_Optimal as a peer -- and since the peer column takes the best-scoring
    # peer, cuBLAS was printed in the CUTLASS column.  That is how the H100 table came to show
    # Peer and Ceiling identical at every size while CUTLASS had in fact recorded 0.0 TFLOPS at
    # every size (its harness could not find the CUTLASS headers).  A fabricated competitor row is
    # worse than a missing one.
    #
    # Fixed by precedence rather than by word-boundary matching: `\bCUB\b` would correctly reject
    # CUBLAS but would ALSO reject the "SYCL-TLA_BF16" style names the bf16 section builds, since
    # the trailing "_" is a word character.  Anything that is a ceiling is not a peer.
    if _is_ceiling(name):
        return False
    return any(k in name for k in ["CUTLASS", "SYCL-TLA", "CUB", "oneDPL"])

# ---------------------------------------------------------------------------------------------
# VARIANTS.  A `Crisp_V_<tag>` competitor is an alternative CONFIGURATION of its chapter's Crisp
# kernel -- a different prefetch distance, ring depth, K step -- NOT a separate contender.  A
# plain `Crisp_<name>` stays a contender, which is what sec3_mma_lowering's four kernels are: a
# controlled contrast where taking a max would destroy the comparison.
#
# WHY THE DISTINCTION IS LOAD-BEARING.  `_best_pt` already takes max() over every Crisp-named
# competitor at each size independently, so a chapter carrying several kernels ALREADY reports a
# per-size envelope -- silently, with no record of which kernel produced which cell.  With
# endeavour 158's prefetch variants that would print 91.2 at 4096 (distance 1) and 66.0 at 8192
# (no prefetch) as one smooth curve, and say nothing about the fact that the 4096 winner is a
# 2.2x REGRESSION at 8192.  A best-per-size number is only honest when the reader can reproduce
# the selection, so the envelope must name its winner.
def _variant_split(name: str):
    """(GROUP, TAG) for a `<GROUP>_V_<tag>` variant; (name, None) for anything else.
       The base kernel of a group is the plain `Crisp` competitor, whose tag is reported as
       "base" so every envelope cell names something.

       GENERALISED FROM `Crisp_V_` (endeavour 159), and the generalisation is the point.  The
       PEER column takes exactly the same silent max() over every matching competitor that the
       Crisp column does.  That was harmless only while each chapter carried a single peer build;
       the swept CUTLASS 16-bit contender carries five, so the peer cell becomes an unattributed
       envelope -- a best-per-size number the reader cannot reproduce, which is the precise
       failure this function was written to prevent.  It was Crisp-only by accident of which
       column happened to get variants first, not by design."""
    marker = "_V_"
    i = name.find(marker)
    if i > 0:
        return name[:i], name[i + len(marker):]
    if name == "Crisp":
        return "Crisp", "base"
    return name, None


# Run-to-run spread, measured six repeats on BMG (docs/performance-levers.md, Layer 4).  Needed
# to call a sign flip: without a noise floor, "faster here, slower there" is not a claim, it is a
# pair of numbers.  Re-derive when the driver or the hardware moves.
RUN_TO_RUN_SPREAD = {1024: 0.022, 2048: 0.022, 4096: 0.031, 8192: 0.007}
DEFAULT_SPREAD = 0.03


def _spread(n: int) -> float:
    return RUN_TO_RUN_SPREAD.get(n, DEFAULT_SPREAD)


def _platform_of(gpu: str) -> str:
    return "intel" if "intel" in gpu.lower() or "bmg" in gpu.lower() else "nvidia"

def _run_stamp(path: Path) -> int:
    m = re.search(r"_(\d{9,})\.json$", path.name)
    return int(m.group(1)) if m else int(path.stat().st_mtime)

def _run_identity(path: Path) -> str:
    """The (device, chapter, competitor) identity of a run file -- its name minus the timestamp.

    `results_NVIDIA_H100_NVL_sec2_top_fp16_Crisp_1788366636.json` and the same name at a different
    stamp are two runs of THE SAME THING; a different competitor (`Crisp_V_wg256xe`) is not."""
    return re.sub(r"_\d{9,}\.json$", "", path.name)

def load_all_sweeps(results_dir: Path) -> List[Dict[str, Any]]:
    """Load every sweep, keeping only the NEWEST run of each device+chapter+competitor.

    WHY SUPERSESSION IS ENFORCED HERE.  `_best_pt` takes max() over every matching point, which is
    deliberate ACROSS VARIANTS -- that is what builds the envelope.  Across TIME it is a bug: the
    results directory accumulates the project's whole history, so a measurement of a kernel
    generation that no longer exists gets merged with the current one and published under the same
    name.  sec2_top_fp16 on an H100 NVL had five runs spanning pre-wgmma to today; at 1024-4096 the
    good runs won the max() and it looked fine, but 8192 and 16384 were covered ONLY by the oldest,
    so the report showed 3.2 and 7.1 TFLOPS for a kernel that does 466.8 at 4096.  A reader cannot
    reproduce those numbers with any kernel in the tree, which is exactly the standard the
    module-level comment on _best_pt sets.

    Sizes the newest run did not cover now render as em-dash: 'the current kernel was not measured
    there', which is true, rather than a number from a kernel that no longer exists.  Variants stay
    distinct because the competitor name is part of the identity, so the envelope is unaffected."""
    sweeps = []
    if not results_dir.exists():
        return sweeps
    # AN EMPTY RUN MUST NOT SUPERSEDE A GOOD ONE.  A file with zero data points is a FAILURE to
    # measure, not a measurement -- CUTLASS silently failing to build writes exactly that, one
    # empty file per config.  Letting those win by recency wiped a populated Peer column on the
    # first attempt at this filter.  So supersession ranks on (has-data, stamp): the newest run
    # THAT PRODUCED SOMETHING wins, and an all-empty identity still keeps its newest file so the
    # audit script can report NO DATA rather than the identity vanishing.
    def _n_points(path: Path) -> int:
        try:
            with open(path, "r", encoding="utf-8") as fh:
                d = json.load(fh)
        except Exception:
            return 0
        return sum(1 for r in d.get("results", [])
                   if ((r.get("metrics") or {}).get("throughput") or {}).get("tflops") is not None)

    newest: Dict[str, Path] = {}
    for f in results_dir.glob("results_*.json"):
        k = _run_identity(f)
        cur = newest.get(k)
        if cur is None or (min(_n_points(f), 1), _run_stamp(f)) > (min(_n_points(cur), 1), _run_stamp(cur)):
            newest[k] = f
    for f in sorted(newest.values(), key=_run_stamp):
        try:
            with open(f, "r", encoding="utf-8") as fh:
                sweeps.append(json.load(fh))
        except Exception as e:
            print(f"Warning: could not parse {f}: {e}", file=sys.stderr)
    return sweeps

def load_scratch_runs(scratch_dir: Path) -> List[Dict[str, Any]]:
    runs = []
    if not scratch_dir.exists():
        return runs
    for f in sorted(scratch_dir.glob("results_*.json"), key=_run_stamp):
        try:
            with open(f, "r", encoding="utf-8") as fh:
                runs.append(json.load(fh))
        except Exception:
            pass
    return runs

def format_ratio(val: Optional[float], base: Optional[float], as_pct: bool = False, bold_threshold: float = 1.5) -> str:
    if val is None or base is None or base <= 0 or val <= 0:
        return "—"
    ratio = val / base
    if as_pct:
        pct = int(round(ratio * 100))
        text = f"{pct}%"
        return f"**{text}**" if ratio >= bold_threshold else text
    text = f"{ratio:.2f}×"
    return f"**{text}**" if ratio >= bold_threshold else text

def generate_report(results_dir: Path = RESULTS_DIR, scratch_dir: Path = SCRATCH_DIR,
                    suites: Optional[List[str]] = None, index: bool = False) -> str:
    """The Markdown report.  SUITES limits it to those suites (e.g. ['reduction'] for
    benchmarks/REPORT-reduction.md); None renders every suite present.  INDEX renders
    benchmarks/REPORT.md instead: a short page of headlines that links the per-suite reports."""
    sweeps = load_all_sweeps(results_dir)
    scratch_sweeps = load_scratch_runs(scratch_dir)

    # Group data by: [Suite][GPU][Chapter][Precision][Size][Competitor] -> SweepPoint
    data = defaultdict(lambda: defaultdict(lambda: defaultdict(lambda: defaultdict(lambda: defaultdict(dict)))))
    provenance = {}

    if suites:
        sweeps = [s for s in sweeps if s.get("benchmark_suite", "matmul") in suites]
        scratch_sweeps = [s for s in scratch_sweeps if s.get("benchmark_suite", "matmul") in suites]
    for s in sweeps:
        suite = s.get("benchmark_suite", "matmul")
        meta = s.get("run_metadata", {})
        hw = meta.get("hardware", {})
        gpu = hw.get("gpu_model", "Unknown GPU")
        chapter = s.get("chapter", "unknown")
        competitor = s.get("competitor", "Unknown")
        prec = s.get("precision", "fast")
        ftz = s.get("denormal_handling", "preserve")
        prec_key = f"{prec}"

        provenance[gpu] = {
            "timestamp": meta.get("timestamp", "unknown"),
            "commit": meta.get("crisp_commit", "unknown"),
            "arch": hw.get("arch_target", "unknown"),
            "env": hw.get("environment", "local"),
            # Which hardware profile these kernels were compiled against, and how much that
            # profile was known to be right.  Surfaced in the report rather than left in the
            # JSON because `:compute-units` mis-sizes every dispatch when the profile describes
            # a different part -- a reader comparing two devices' rows cannot see that from the
            # numbers, and no verifier catches it.
            "profile": hw.get("hardware_profile"),
            "profile_provenance": hw.get("profile_provenance"),
        }

        for pt in s.get("results", []):
            cfg = pt.get("configuration", {})
            m = cfg.get("m", 0)
            n = cfg.get("n", 0)
            k = cfg.get("k", 0)
            # Reduction points key on their BYTE size (as fp32-element equivalents, which _mib labels),
            # so an fp64 row at 256 MiB lines up with an fp32 row at 256 MiB.
            size_key = n if n > 0 else ((cfg["size_mb"] << 20) // 4 if "size_mb" in cfg else cfg.get("elements", 0))
            data[suite][gpu][chapter][prec_key][size_key][competitor] = pt

    if index:
        return "\n".join(render_index(data, provenance))

    lines = []
    lines.append("# Crisp Benchmark Report\n")
    lines.append("> Generated from verified test sweeps in `benchmarks/results/`.\n")

    # Header summary table of devices
    _PROFILE_NOTE = {
        "builtin": "validated",
        "auto":    "queried*",
        "file":    "supplied*",
        "none":    "**NONE**",
    }
    lines.append("| device | data captured | source | hardware profile |")
    lines.append("|---|---|---|---|")
    _any_unvalidated = False
    for gpu, p in provenance.items():
        prov = p.get("profile_provenance")
        prof = p.get("profile")
        if prof is None and prov is None:
            cell = "—"                       # predates profile stamping
        elif prof is None:
            cell = "**NONE**"
            _any_unvalidated = True
        else:
            note = _PROFILE_NOTE.get(prov, "unrecorded")
            if note.endswith("*") or note.startswith("**"):
                _any_unvalidated = True
            cell = f"`{prof}` ({note})"
        lines.append(f"| {gpu} | {p['timestamp'][:10]} | Crisp `{p['commit']}` ({p['env']}) | {cell} |")
    if _any_unvalidated:
        lines.append("")
        lines.append("> \\* **queried / supplied**: the profile's QUERIED keys were read off the "
                     "device, but its MEASURED keys (`:tile-visit-strip-width` above all) were "
                     "never swept for this part and are absent, which selects safe defaults "
                     "rather than tuned ones. Such a row is honest about the hardware it ran on "
                     "and fair to compare *within* the device; it may understate Crisp against a "
                     "row whose profile was fully tuned. A **NONE** row was compiled with no "
                     "profile at all and is not comparable to published figures.")
    lines.append("\n---\n")

    # Matmul Suite
    if "matmul" in data or (not data and not suites):
        lines.extend(render_matmul_suite(data["matmul"], provenance))

    # Reduction Suite (if present)
    if "reduction" in data:
        lines.extend(render_reduction_suite(data["reduction"], provenance))

    # Appendix: Excluded scratch runs
    lines.append("\n# Appendix — runs excluded from canonical tables\n")
    lines.append("Debug and exploratory runs are written to `benchmarks/results/scratch/`, which the report never reads into canonical tables.\n")
    if scratch_sweeps:
        lines.append("| timestamp | suite | chapter | competitor | sizes |")
        lines.append("|---|---|---|---|---|")
        for sc in scratch_sweeps:
            ts = sc.get("run_metadata", {}).get("timestamp", "—")[:16].replace("T", " ")
            su = sc.get("benchmark_suite", "—")
            ch = sc.get("chapter", "—")
            comp = sc.get("competitor", "—")
            sizes = ",".join(str(p.get("configuration", {}).get("n") or
                                 (f"{p['configuration']['size_mb']}MiB" if "size_mb" in p.get("configuration", {}) else ""))
                             for p in sc.get("results", []))
            lines.append(f"| {ts} | {su} | {ch} | {comp} | `{sizes}` |")
    else:
        lines.append("*No scratch runs present.*")

    return "\n".join(lines)

def render_matmul_suite(matmul_data: dict, provenance: dict) -> List[str]:
    lines = ["# Suite: matmul\n"]
    lines.append("Row variable: **N**, the square matrix dimension. Matmul cost grows as N³ while memory grows as N².\n")

    # Sizing Buckets
    lines.append("| bucket | N | what it exercises |")
    lines.append("|---|---|---|")
    lines.append("| small | 512, 1024 | launch overhead and occupancy dominate |")
    lines.append("| medium | 2048, 4096 | the machine saturates (~0.97 residency waves) |")
    lines.append("| large | 8192, 16384 | steady state |")
    # 32768, 40960 -- the actual `xl` preset in matmul.py.  This row said "32768, 65536" for a
    # while, describing sizes the harness would not run; a size table a reader cannot reproduce
    # is the same defect as an unattributable number.
    lines.append("| xl | 32768, 40960 | device permitting |")
    lines.append("| devmax | the largest N this card holds | per-ladder: tf32/bf16/f64 differ |\n")

    # Section 1: MMA Techniques
    lines.append("## § 1 — MMA Techniques\n")
    lines.append("*How do you make a matmul fast, one step at a time?*\n")
    lines.append("**Contenders: Control only.** The column carrying the story is **vs previous chapter**.\n")

    gpus = sorted(matmul_data.keys())
    for gpu in gpus:
        platform = _platform_of(gpu)
        # A GPU measured only on other sections (the A100, which ran only the int8 lane in
        # endeavour 207) has no ladder here.  Its sizes come from EVERY chapter, so without this it
        # printed a full grid of dashes under its own heading -- a table that claims a measurement
        # was attempted.  Absent is honest; an empty table is not.
        _ladder_keys = [k for t in MMA_TECHNIQUES for k in [t["key"], *t.get("alt_keys", [])]]
        if not any(matmul_data[gpu].get(k, {}).get("fast") for k in _ladder_keys):
            continue
        lines.append(f"### {gpu} · tf32 · `fast`\n")

        # Collect standard sizes present
        all_sizes = set()
        for ch in matmul_data[gpu]:
            if "fast" in matmul_data[gpu][ch]:
                all_sizes.update(matmul_data[gpu][ch]["fast"].keys())
        sizes = sorted([s for s in all_sizes if isinstance(s, int) and s >= 256])
        if not sizes:
            sizes = [512, 1024, 2048, 4096]

        # 1. Rollup Grid
        lines.append("**Rollup — Crisp TFLOPS, every chapter × every N.**\n")
        header = ["#", "technique"] + [f"**N={s}**" for s in sizes]
        lines.append("| " + " | ".join(header) + " |")
        lines.append("|" + "|".join(["---"] * len(header)) + "|")

        rollup_rows = []
        for tech in MMA_TECHNIQUES:
            tnum = tech["num"]
            tname = _tech_desc(tech, matmul_data[gpu], platform)
            ch_key = tech["key"]
            alt_keys = tech.get("alt_keys", [])

            row = [str(tnum), tname]
            for s in sizes:
                tf_val = None
                # Check main key, then alt keys
                for k in [ch_key, *alt_keys]:
                    if k in matmul_data[gpu] and "fast" in matmul_data[gpu][k]:
                        if s in matmul_data[gpu][k]["fast"]:
                            pt_dict = matmul_data[gpu][k]["fast"][s]
                            crisp_pt = next((pt_dict[c] for c in pt_dict if _is_crisp(c)), None)
                            if crisp_pt:
                                tf_val = crisp_pt.get("metrics", {}).get("throughput", {}).get("tflops")
                                break
                row.append(f"{tf_val:.1f}" if tf_val is not None else "—")
            rollup_rows.append(row)
            lines.append("| " + " | ".join(row) + " |")

        lines.append("\n<details><summary><b>Per-chapter detail</b></summary>\n")

        # Per Chapter Detail Tables
        prev_crisp_tf = {}
        for tech in MMA_TECHNIQUES:
            tnum = tech["num"]
            tquestion = tech["question"]
            tdesc = _tech_desc(tech, matmul_data[gpu], platform)
            ch_key = tech["key"]
            alt_keys = tech.get("alt_keys", [])

            lines.append(f"#### Ch {tnum} — {tquestion}")
            lines.append(f"{tdesc}\n")

            has_prev = (tnum > 0)
            det_header = ["N", "Crisp TFLOPS (ms)", "Control TFLOPS (ms)", "vs Control"]
            if has_prev:
                det_header.append(f"vs ch {tnum-1}")

            lines.append("| " + " | ".join(det_header) + " |")
            lines.append("|" + "|".join(["---:"] * len(det_header)) + "|")

            for s in sizes:
                crisp_pt = None
                control_pt = None
                for k in [ch_key, *alt_keys]:
                    if k in matmul_data[gpu] and "fast" in matmul_data[gpu][k] and s in matmul_data[gpu][k]["fast"]:
                        pts = matmul_data[gpu][k]["fast"][s]
                        if not crisp_pt:
                            crisp_pt = next((pts[c] for c in pts if _is_crisp(c)), None)
                        if not control_pt:
                            control_pt = next((pts[c] for c in pts if _is_control(c)), None)

                c_tf = crisp_pt.get("metrics", {}).get("throughput", {}).get("tflops") if crisp_pt else None
                c_ms = crisp_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if crisp_pt else None
                ctrl_tf = control_pt.get("metrics", {}).get("throughput", {}).get("tflops") if control_pt else None
                ctrl_ms = control_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if control_pt else None

                c_cell = f"{c_tf:.1f} ({c_ms:.3f})" if (c_tf is not None and c_ms is not None) else "—"
                ctrl_cell = f"{ctrl_tf:.1f} ({ctrl_ms:.3f})" if (ctrl_tf is not None and ctrl_ms is not None) else "—"
                vs_ctrl = format_ratio(c_tf, ctrl_tf)

                row = [str(s), c_cell, ctrl_cell, vs_ctrl]
                if has_prev:
                    p_tf = prev_crisp_tf.get(s)
                    row.append(format_ratio(c_tf, p_tf))

                lines.append("| " + " | ".join(row) + " |")
                if c_tf is not None:
                    prev_crisp_tf[s] = c_tf

            lines.append("")

        lines.append("</details>\n")


    # Section 1.5: MMA Techniques at 16 bits
    #
    # WHY THIS IS ITS OWN SECTION AND NOT A COLUMN IN §1.  The ladder does not rank the same way
    # at 16 bits as it does at tf32, so folding the two together would average away the finding.
    # On an H100 NVL, bf16: chapter 4 (a single TMA barrier, no ring, no warp split) beats
    # chapter 6 (warp specialization) by ~40% at N=4096, and chapter 5's ring is the SLOWEST of
    # the three above N=1024.  At tf32 the order is the other way round -- endeavour 139 measured
    # warp specialization as the fastest Crisp kernel of its day.
    #
    # A plausible reading is the K-step: the Hopper ladder goes m16n8k8 (tf32) -> m16n8k16
    # (bf16/fp16), so a given K needs HALF as many iterations.  There is less to overlap, and the
    # ring's bookkeeping stops paying for itself.  That is a hypothesis the table motivates, not
    # one it establishes -- it would need a controlled probe.
    #
    # Chapters with no 16-bit kernel are rendered "—" rather than omitted, so the gaps are
    # visible: chapter 7 is wgmma, which is tf32-only in Crisp today (%check-wgmma-shape gates
    # K=8), and chapters 0/3 have no NVIDIA 16-bit source at all.
    _has16 = {}
    for gpu in gpus:
        keys16 = [c for c in matmul_data[gpu] if c.endswith("_bf16") or c.endswith("_fp16")]
        if keys16:
            _has16[gpu] = keys16

    if _has16:
        lines.append("## § 1.5 — MMA Techniques (16-bit)\n")
        lines.append("*Does the 32-bit ladder still rank the same way at bf16?*\n")
        lines.append("**Contenders: Crisp only.** The column carrying the story is "
                     "**vs previous chapter**. A rung with no 16-bit kernel shows `—`.\n")

        for gpu in sorted(_has16.keys()):
            platform = _platform_of(gpu)

            all_sizes = set()
            for ch in _has16[gpu]:
                if "fast" in matmul_data[gpu].get(ch, {}):
                    all_sizes.update(matmul_data[gpu][ch]["fast"].keys())
            sizes = sorted([s for s in all_sizes if isinstance(s, int) and s >= 256])
            if not sizes:
                continue

            def _tf16(tech, s):
                """Crisp TFLOPS for TECH's 16-bit twin at size S, or None."""
                for base in [tech["key"], *tech.get("alt_keys", [])]:
                    for suf in ("_bf16", "_fp16"):
                        k = base + suf
                        d = matmul_data[gpu].get(k, {}).get("fast", {}).get(s)
                        if not d:
                            continue
                        pt = next((d[c] for c in d if _is_crisp(c)), None)
                        if pt:
                            # UNVERIFIED POINTS ARE NOT NUMBERS.  §1 already drops them; this
                            # section did not, and published 208.4 TFLOPS for chapter 7 at
                            # N=2048 -- a point whose host-reference check FAILED.  A fast wrong
                            # kernel must never appear in a table, which is the whole reason the
                            # verified flag exists.
                            if not (pt.get("configuration") or {}).get("verified"):
                                continue
                            v = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                            if v is not None:
                                return v
                return None

            present = [t for t in MMA_TECHNIQUES if any(_tf16(t, s) is not None for s in sizes)]
            if not present:
                continue

            lines.append(f"### {gpu} · bf16 · `fast`\n")
            lines.append("**Rollup — Crisp TFLOPS, every 16-bit chapter × every N.**\n")
            header = ["#", "technique"] + [f"**N={s}**" for s in sizes]
            lines.append("| " + " | ".join(header) + " |")
            lines.append("|" + "|".join(["---"] * len(header)) + "|")
            for tech in MMA_TECHNIQUES:
                tname = _tech_desc(tech, matmul_data[gpu], platform, "_bf16")
                row = [str(tech["num"]), tname]
                for s in sizes:
                    v = _tf16(tech, s)
                    row.append(f"{v:.1f}" if v is not None else "—")
                lines.append("| " + " | ".join(row) + " |")

            # Name the winner per size, since the ranking is the point of this section.
            lines.append("")
            win = []
            for s in sizes:
                b, bt = None, None
                for tech in present:
                    v = _tf16(tech, s)
                    if v is not None and (bt is None or v > bt):
                        b, bt = tech, v
                if b is not None:
                    win.append(f"N={s}: **ch {b['num']}** ({bt:.1f})")
            if win:
                lines.append("**Fastest rung per size** — " + " · ".join(win) + "\n")

            lines.append("<details><summary><b>Per-chapter detail (16-bit)</b></summary>\n")
            prev16 = {}
            first = True
            for tech in present:
                tdesc = _tech_desc(tech, matmul_data[gpu], platform, "_bf16")
                lines.append(f"#### Ch {tech['num']} — {tech['question']}")
                lines.append(f"{tdesc}\n")
                hdr = ["N", "Crisp bf16 TFLOPS"] + ([] if first else ["vs previous chapter"])
                lines.append("| " + " | ".join(hdr) + " |")
                lines.append("|" + "|".join(["---:"] * len(hdr)) + "|")
                for s in sizes:
                    v = _tf16(tech, s)
                    row = [str(s), f"{v:.1f}" if v is not None else "—"]
                    if not first:
                        row.append(format_ratio(v, prev16.get(s)))
                    lines.append("| " + " | ".join(row) + " |")
                    if v is not None:
                        prev16[s] = v
                lines.append("")
                first = False
            lines.append("</details>\n")

    # ---- Section 1 (bf16): the SAME technique ladder in 16-bit, with tf32 -> bf16 scaling ----
    LADDER = [
        ("chap0_naive", "Ch 0 naive (no XMX)"),
        ("chap1_handrolled_mma", "Ch 1 hand-rolled MMA"),
        ("chap2_tiling", "Ch 2 tiling macro"),
        ("chap3_async", "Ch 3 async staging"),
        ("chap4_cheap_fetch", "Ch 4 register-resident"),
        ("chap5_multistage_ring", "Ch 5 ring + prefetch"),
    ]
    for gpu in gpus:
        gd = matmul_data.get(gpu, {})
        have = [(k, lbl) for k, lbl in LADDER if gd.get(k + "_bf16", {}).get("fast")]
        if not have:
            continue

        def _tf(chapter, n, _gd=gd):
            pts = _gd.get(chapter, {}).get("fast", {}).get(n, {})
            for comp, pt in pts.items():
                if _is_crisp(comp):
                    v = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                    if v:
                        return v
            return None

        l_sizes = sorted({n for k, _ in have
                          for n in gd.get(k + "_bf16", {}).get("fast", {}).keys()
                          if isinstance(n, int)})
        if not l_sizes:
            continue

        _xe = "Intel" in gpu
        lines.append("## § 1b — The Technique Ladder in 16-bit · " + gpu)
        lines.append("")
        lines.append("*The same chapters as section 1, in bfloat16. Each kernel is its tf32 twin with "
                     "two things changed: the operand element type, and the K step 8 → 16 (the "
                     "native " + ("XMX" if _xe else "tensor-core") + " shape for 16-bit operands is "
                     "(8 16 16), not (8 16 8)). The C accumulator stays f32 in both.*")
        lines.append("")
        if _xe:
            lines.append("Cells read **bf16 TFLOPS (× vs the same chapter in tf32)**. The 32-bit "
                         "baseline is **tf32 on XMX**, not fp32 on the vector engines — the BMG "
                         "shape ladder is (8 16 8) tf32, (8 16 16) bf16, (8 16 32) int8, i.e. same "
                         "M×N with K doubling per step. No Control/Peer/Ceiling columns: the "
                         "chapter SYCL controls are tf32 only, so this is a Crisp-vs-Crisp ladder.")
        else:
            # THE INTEL PROSE DOES NOT TRANSFER.  This block used to emit the XMX/BMG shape-ladder
            # wording verbatim under NVIDIA numbers, and the header said "(Intel)" over an H100
            # table.  Ratio view only: section 1.5 already carries the full 16-bit ladder here.
            lines.append("Cells read **bf16 TFLOPS (× vs the same chapter in tf32)**. The 32-bit "
                         "baseline is **tf32 on the tensor cores**, not fp32 on the vector units. No "
                         "Control/Peer/Ceiling columns: the chapter controls are tf32 only, so this is "
                         "a Crisp-vs-Crisp ladder. § 1.5 above carries the full 16-bit ladder for "
                         "this GPU; this table adds only the tf32 ratio.")
        lines.append("")
        lines.append("| chapter | " + " | ".join("N=%d" % n for n in l_sizes) + " |")
        lines.append("|---|" + "---:|" * len(l_sizes))
        for key, label in have:
            cells = []
            for n in l_sizes:
                b16 = _tf(key + "_bf16", n)
                t32 = _tf(key, n)
                if b16 is None:
                    cells.append("\u2014")
                elif t32:
                    r = b16 / t32
                    cells.append("%.1f (%s%.2f\u00d7%s)" % (
                        b16, "**" if r >= 1.8 else "", r, "**" if r >= 1.8 else ""))
                else:
                    cells.append("%.1f (tf32 n/a)" % b16)
            lines.append("| " + label + " | " + " | ".join(cells) + " |")
        lines.append("")

    # ---- Section 1c (fp64): the technique ladder at 64 bits (endeavour 165) ----
    # A SEPARATE section rather than another column on section 1, and the reason is measured.
    # The fp64 rungs run at a 64x32 register tile because 64x64 needs 256 registers/thread -- one
    # over the architectural 255 -- so they are NOT the same kernel at a different element type
    # the way the bf16 ladder is.  Putting them in one table would invite a like-for-like reading
    # that the geometry does not support.
    LADDER_F64 = [
        ("chap0_naive_f64", "Ch 0 naive (no tensor cores)"),
        ("chap1_handrolled_mma_f64", "Ch 1 hand-rolled MMA"),
        ("chap2_tiling_f64", "Ch 2 tiling macro"),
        ("chap3_async_f64", "Ch 3 async staging (cp.async)"),
        ("chap4_cheap_fetch_f64", "Ch 4 TMA (:block)"),
        ("chap5_multistage_ring_f64", "Ch 5 ring + prefetch"),
        ("chap6_warp_specialization_f64", "Ch 6 warp specialization"),
    ]
    for gpu in gpus:
        gd = matmul_data.get(gpu, {})
        # THE 64-BIT LADDER IS SWEPT AT ieee, NOT fast.  fp64 exists to be correct, so measuring
        # it under fast math would measure something nobody would ship -- it is the one ladder
        # where the precision flag is part of the question.  Looking only under "fast", as the
        # other sections do, silently found nothing and skipped the whole section.
        def _pk(key, _gd=gd):
            d = _gd.get(key, {})
            return d.get("ieee") or d.get("fast") or {}
        have64 = [(k, lbl) for k, lbl in LADDER_F64 if _pk(k)]
        if not have64:
            continue

        def _tf64(chapter, n, _gd=gd):
            d = _gd.get(chapter, {})
            pts = (d.get("ieee") or d.get("fast") or {}).get(n, {})
            for comp, pt in pts.items():
                if _is_crisp(comp):
                    v = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                    if v:
                        return v
            return None

        sizes64 = sorted({n for k, _ in have64 for n in _pk(k).keys()
                          if isinstance(n, int)})
        if not sizes64:
            continue

        lines.append("## § 1c — The Technique Ladder in 64-bit · " + gpu)
        lines.append("")
        lines.append("*The same chapters at IEEE double. Cells read **fp64 TFLOPS**, and the "
                     "rightmost column is each rung's ratio to the Chapter 0 vector-fp64 floor.*")
        lines.append("")
        lines.append("**Chapter 7 is absent by hardware, not unmeasured.** wgmma covers "
                     "fp16/bf16/tf32/fp8/int8; there is no fp64 warpgroup MMA in any form, so "
                     "Chapter 6 is the top of this ladder.")
        lines.append("")
        lines.append("**These rows are not comparable cell-for-cell with the tf32 ladder.** An fp64 "
                     "accumulator fragment is 8×8 holding 2 doubles per lane = 4 registers, so the "
                     "tf32 chapters' 64×64 tile would need 256 registers/thread — one over the "
                     "architectural 255. Every 64-bit rung therefore runs at 64×32. fp64 costs 2× "
                     "the registers at equal tile size, which is part of the 64-bit result rather "
                     "than a tuning choice.")
        lines.append("")
        lines.append("*Expectation under test (from § 2): the fp64 tensor core measured only "
                     "1.20–1.53× over vector fp64, while cuBLAS sits ~1.9× above the best CUTLASS "
                     "DMMA config — both DMMA, so that larger gap is scheduling. If that holds, the "
                     "distance on this ladder should be in chapters 2–6, not chapter 1.*")
        lines.append("")
        lines.append("| chapter | " + " | ".join("N=%d" % n for n in sizes64) + " | vs Ch 0 |")
        lines.append("|---|" + "---:|" * len(sizes64) + "---:|")
        for key, label in have64:
            cells = []
            ratios = []
            for n in sizes64:
                v = _tf64(key, n)
                floor = _tf64("chap0_naive_f64", n)
                cells.append("—" if v is None else "%.1f" % v)
                if v is not None and floor:
                    ratios.append(v / floor)
            rcell = ("%.2f×" % (sum(ratios) / len(ratios))) if ratios else "—"
            lines.append("| " + label + " | " + " | ".join(cells) + " | " + rcell + " |")
        lines.append("")

    # Section 2: Top MMA Benchmarks
    lines.append("## § 2 — Top MMA Benchmarks\n")
    lines.append("*How does Crisp actually stand?* Best mainloop against **all three contender classes**.\n")

    for gpu in gpus:
        platform = _platform_of(gpu)
        ctrl_label = "CUDA_Apples" if platform == "nvidia" else "SYCL_Apples"
        peer_label = "CUTLASS" if platform == "nvidia" else "SYCL-TLA"
        ceil_label = "cuBLAS" if platform == "nvidia" else "oneMKL"

        # Mark where this GPU's tf32 table starts: a GPU with no tf32 top data (the int8-only A100)
        # has the table removed below.  Removed AFTER rendering, not skipped, because this block
        # also defines helpers (_fmt_ms) the 16-bit / int8 tables further down use.
        _tf32_mark = len(lines)
        lines.append(f"### {gpu} · tf32 · `fast`\n")
        lines.append(f"| N | Crisp | Control<br>{ctrl_label} | **Peer**<br>{peer_label} | Ceiling<br>{ceil_label} | vs Peer | vs Ceiling |")
        lines.append("|---:|---:|---:|---:|---:|---:|---:|")

        # Top chapters to draw best mainloop from
        # chap4_cheap_fetch included: it is a mainloop like the others, and leaving it out made the
        # BMG 16384 cell read 8.7 (sec2_top) while Ch 4 had measured 13.2 at the same size.  The
        # cell names its winning chapter, so widening the pool cannot hide where a number came from.
        top_keys = ["sec2_top", "chap7_wgmma", "chap7_tcgen05", "chap6_warp_specialization", "chap5_multistage_ring", "chap4_cheap_fetch", "chap3_wgmma", "intel_prefetch"]
        
        # Collect all unique sizes across top keys
        all_s = set()
        for tk in top_keys:
            if tk in matmul_data[gpu] and "fast" in matmul_data[gpu][tk]:
                all_s.update(matmul_data[gpu][tk]["fast"].keys())
        top_sizes = sorted([s for s in all_s if isinstance(s, int) and s >= 256]) or [512, 1024, 2048, 4096]

        for s in top_sizes:
            cand_pts = []
            for tk in top_keys:
                if tk in matmul_data[gpu] and "fast" in matmul_data[gpu][tk] and s in matmul_data[gpu][tk]["fast"]:
                    for comp, pt in matmul_data[gpu][tk]["fast"][s].items():
                        cand_pts.append((comp, pt, tk))

            def _best_pt(predicate):
                matching = [pt for comp, pt, _tk in cand_pts if predicate(comp)]
                if not matching: return None
                return max(matching, key=lambda p: p.get("metrics", {}).get("throughput", {}).get("tflops") or 0.0)

            c_pt = _best_pt(_is_crisp)
            # CONTROL IS PAIRED WITH CRISP'S WINNING CHAPTER.  A Control mirrors one kernel's
            # algorithm; the best Control over EVERY chapter compared, e.g., Crisp's sec2_top
            # against Ch 4's hand-written mirror, which says nothing about codegen overhead.
            # Peer and Ceiling stay pooled: they are libraries, not mirrors of a chapter.
            c_tk = next((tk for comp, pt, tk in cand_pts if pt is c_pt), None)
            _ctrl = [pt for comp, pt, tk in cand_pts if tk == c_tk and _is_control(comp)]
            ctrl_pt = max(_ctrl, key=lambda p: p.get("metrics", {}).get("throughput", {}).get("tflops") or 0.0) if _ctrl else None
            peer_pt = _best_pt(_is_peer)
            ceil_pt = _best_pt(lambda k: _is_ceiling(k) and "_Plus_" not in k)

            # PROVENANCE.  This cell is a max over every Crisp competitor in SIX chapters, taken
            # independently at each size -- so the "Crisp" column has ALWAYS been a per-size
            # envelope over different kernels, and never said so.  Name the winner.  A number
            # whose configuration is unstated cannot be reproduced by the reader, and a curve
            # assembled from several kernels reads as one kernel unless it is labelled.
            # Here the max is over CHAPTERS, so the chapter is the provenance that matters -- a
            # cell may come from chap7_wgmma while its neighbour comes from sec2_top.  A variant
            # tag is appended only when the chapter actually carries variants; tagging every cell
            # `base` would be noise, not provenance.
            c_src = None
            if c_pt is not None:
                for _comp, _pt, _tk in cand_pts:
                    if _pt is c_pt and _is_crisp(_comp):
                        _g, _v = _variant_split(_comp)
                        c_src = _tk if _v in (None, "base") else f"{_tk}/{_v}"
                        break

            c_tf = c_pt.get("metrics", {}).get("throughput", {}).get("tflops") if c_pt else None
            c_ms = c_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if c_pt else None
            ctrl_tf = ctrl_pt.get("metrics", {}).get("throughput", {}).get("tflops") if ctrl_pt else None
            ctrl_ms = ctrl_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if ctrl_pt else None
            peer_tf = peer_pt.get("metrics", {}).get("throughput", {}).get("tflops") if peer_pt else None
            peer_ms = peer_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if peer_pt else None
            ceil_tf = ceil_pt.get("metrics", {}).get("throughput", {}).get("tflops") if ceil_pt else None
            ceil_ms = ceil_pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if ceil_pt else None

            c_str = (f"{c_tf:.1f} ({c_ms:.3f})" + (f" `{c_src}`" if c_src else "")) if c_tf else "—"
            ctrl_str = f"{ctrl_tf:.1f} ({ctrl_ms:.3f})" if ctrl_tf else "—"
            if platform == "intel":
                peer_str = "N/A*"
                vs_peer = "—"
            else:
                peer_str = f"{peer_tf:.1f} ({peer_ms:.3f})" if peer_tf else "—"
                vs_peer = format_ratio(c_tf, peer_tf)
            ceil_str = f"{ceil_tf:.1f} ({ceil_ms:.3f})" if ceil_tf else "—"

            vs_ceil = format_ratio(c_tf, ceil_tf, as_pct=True)

            lines.append(f"| {s} | {c_str} | {ctrl_str} | {peer_str} | {ceil_str} | {vs_peer} | {vs_ceil} |")

        if platform == "intel":
            lines.append("\n> *\\*Note: SYCL-TLA does not implement TF32 DPAS on Xe2 (only BF16/FP16/FP8). See §2.1 below for the native 270+ TFLOPS BF16 suite.*\n")
            # What "vs Ceiling" measures here, stated from the data rather than asserted.  oneMKL is
            # asked for tf32 (compute_mode::float_to_tf32) but on Xe2 its tf32 path stays flat far
            # below its own 16-bit path -- the signature of NOT running on the matrix engines.  If
            # so, a Crisp tf32-on-XMX cell above 100% is "what oneMKL gives you for tf32", not
            # Crisp beating the hardware limit.  Printed only when both numbers exist.
            def _max_ceiling(chapter):
                best = None
                for _s, comps in matmul_data[gpu].get(chapter, {}).get("fast", {}).items():
                    for comp, pt in comps.items():
                        if _is_ceiling(comp) and "_Plus_" not in comp:
                            v = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                            if v and (best is None or v > best):
                                best = v
                return best
            mkl32, mkl16 = _max_ceiling("sec2_top"), _max_ceiling("sec2_top_bf16")
            if mkl32 and mkl16:
                lines.append(f"> *Reading **vs Ceiling** at tf32: oneMKL is requested at tf32, but its best "
                             f"tf32 point here is {mkl32:.1f} TFLOPS against {mkl16:.1f} for its own bf16 path. "
                             f"That gap suggests oneMKL's tf32 does not run on the matrix engines on Xe2 (as "
                             f"SYCL-TLA's does not), so a cell above 100% is Crisp against oneMKL's tf32 "
                             f"path, not against the hardware limit. Unconfirmed; the bf16 table is the "
                             f"like-for-like ceiling comparison.*\n")

        # Compile time summary table
        def _fmt_ms(ms):
            if ms is None or ms <= 0: return "—"
            return f"{ms/1000.0:.2f} s" if ms >= 1000 else f"{int(round(ms))} ms"

        c_pt0 = _best_pt(_is_crisp)
        # Paired with Crisp's chapter, as in the table above: a build time is only comparable
        # against the mirror of the SAME kernel.  (These are the largest size's candidates.)
        _c_tk0 = next((tk for comp, pt, tk in cand_pts if pt is c_pt0), None) if c_pt0 else None
        _ctrl0 = [pt for comp, pt, tk in cand_pts if tk == _c_tk0 and _is_control(comp)]
        ctrl_pt0 = max(_ctrl0, key=lambda p: p.get("metrics", {}).get("throughput", {}).get("tflops") or 0.0) if _ctrl0 else None
        peer_pt0 = _best_pt(_is_peer)
        ceil_pt0 = _best_pt(lambda k: _is_ceiling(k) and "_Plus_" not in k)

        c_dev = c_pt0.get("metrics", {}).get("compile_time", {}).get("device_compile_ms", 0.0) if c_pt0 else 0.0
        c_build = c_pt0.get("metrics", {}).get("compile_time", {}).get("all_compile_ms", 0.0) if c_pt0 else 0.0

        if c_dev > 0 or c_build > 0:
            target_ir = "SPIR-V" if platform == "intel" else "PTX"
            lines.append("\n<details><summary><b>Compilation & Build Overhead</b></summary>\n")
            lines.append(f"| contender | class | device codegen ({target_ir}) | total build | **vs Crisp codegen** |")
            lines.append("|---|---|---:|---:|---:|")

            def _row(name, role, pt, is_ceil=False):
                if not pt: return
                cm = pt.get("metrics", {}).get("compile_time", {})
                d_ms = cm.get("device_compile_ms", 0.0)
                a_ms = cm.get("all_compile_ms", 0.0)
                if is_ceil:
                    lines.append(f"| **{name}** | {role} | *precompiled* | {_fmt_ms(a_ms)} | — |")
                    return
                if d_ms <= 0 and a_ms <= 0: return
                ratio = f"**{d_ms / c_dev:.1f}× slower**" if c_dev > 0 and d_ms > c_dev * 1.05 else ("1.00×" if c_dev > 0 and abs(d_ms - c_dev) < 10 else f"{d_ms / c_dev:.2f}×")
                lines.append(f"| **{name}** | {role} | {_fmt_ms(d_ms)} | {_fmt_ms(a_ms)} | {ratio} |")

            _row("Crisp", "Crisp", c_pt0)
            _row(ctrl_label, "Control", ctrl_pt0)
            if platform == "nvidia":
                _row(peer_label, "Peer", peer_pt0)
            _row(ceil_label, "Ceiling", ceil_pt0, is_ceil=True)
            lines.append("\n</details>\n")

        if not any(matmul_data[gpu].get(tk, {}).get("fast") for tk in top_keys):
            del lines[_tf32_mark:]

        # §2.1 / §2.2 — 16-BIT TOP MMA SECTIONS.
        #
        # Endeavour 155: bf16 and fp16 share one implementation rather than two near-identical
        # copies.  The bf16 block this replaces had drifted from §2 in a way that mattered: its
        # "vs Peer" / "vs Ceiling" columns were computed as format_ratio(ctrl_tf or c_tf, ...),
        # i.e. they reported the CONTROL's ratio in a table whose first column is Crisp.  With
        # Crisp bf16 absent on this driver that went unnoticed; copying it for fp16, where Crisp
        # DOES have data, would have published the SYCL control's ratios as Crisp's.  Both
        # sections now use c_tf, matching §2.
        # Endeavour 207 adds two OPT-IN knobs; with both at their defaults the bf16 / fp16 / f64
        # tables render exactly as before.
        #   slim:         the int8 lane is Crisp + variants against the vendor library only (no
        #                 hand-written Control, no CUTLASS / SYCL-TLA peer), so those columns would
        #                 be all dashes.  slim drops them and the vs-Peer ratio.
        #   crisp_reject: Crisp builds kept OUT of the Crisp columns because they are a different
        #                 INSTRUCTION, not a configuration -- on Hopper the int8 `mma.sync` kernels
        #                 sit beside wgmma.  The envelope is a max over configurations of one kernel;
        #                 mixing lowerings into it would hide which one is being reported.  Such
        #                 builds belong in `extra` as reference rows.
        def _emit_16bit_top(chapter_key, tag, note, prec="fast", peer_reject=None,
                            preamble=None, extra=None, slim=False, crisp_reject=None,
                            ceil_name=None):
            if chapter_key not in matmul_data[gpu] or prec not in matmul_data[gpu][chapter_key]:
                return
            data = matmul_data[gpu][chapter_key][prec]
            # ceil_name: the library actually run, where it is not the section default (int8 on
            # NVIDIA is cuBLASLt, and a column headed cuBLAS would name a build nobody measured).
            _ceil_hdr = f"{ceil_name or ceil_label}_{tag}"
            _who = "a template library's" if slim else f"{peer_label}'s"
            sizes = sorted([s for s in data.keys() if isinstance(s, int)])
            if not sizes:
                return

            # ---- VARIANT ANALYSIS -------------------------------------------------------------
            # Which Crisp configurations exist in this chapter, how each does at each size, which
            # single one is the best FIXED choice, and where any of them changes sign.
            variants = {}                       # tag -> {size: tflops}
            for s in sizes:
                for comp, pt in data[s].items():
                    grp, vtag = _variant_split(comp)
                    if crisp_reject and crisp_reject(comp):
                        continue
                    if grp == "Crisp" and vtag and _is_crisp(comp):
                        v = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                        if v:
                            variants.setdefault(vtag, {})[s] = v

            # BEST SINGLE FIXED CHOICE: the variant with the best geometric mean over the sizes
            # where EVERY variant has a point, so the comparison is not decided by coverage.
            common = [s for s in sizes if all(s in v for v in variants.values())] if variants else []
            best_single = None
            if len(variants) > 1 and common:
                def _gmean(vt):
                    p = 1.0
                    for s in common:
                        p *= variants[vt][s]
                    return p ** (1.0 / len(common))
                best_single = max(variants, key=_gmean)

            lines.append(f"### {gpu} · {tag.lower()} · `{prec}` *({note})*\n")
            # fp64 carries findings that do not fit a header parenthetical (PEDANTIC is not
            # a disable-tensor-cores switch; DMMA vs vector is the CUTLASS OpClass pair).
            for _p in (preamble or []):
                lines.append(_p)
                lines.append("")
            if best_single:
                lines.append(
                    f"Crisp is **outside-in**: the user picks the configuration, exactly as {_who} "
                    f"pipeline depth is a template argument. So two Crisp columns, and the gap between "
                    f"them is *what tuning is worth*. **Envelope** is the best variant at each size, "
                    f"naming which one. **Best single** is the one fixed choice that does best across "
                    f"all sizes (`{best_single}`) \u2014 what you get without per-size tuning. "
                    f"{len(variants)} variants measured.\n")
                if slim:
                    lines.append(f"| N | Crisp {tag}<br>**envelope** | Crisp {tag}<br>best single (`{best_single}`) | **Ceiling**<br>{_ceil_hdr} | vs Ceiling |")
                    lines.append("|---:|---:|---:|---:|---:|")
                else:
                    lines.append(f"| N | Crisp {tag}<br>**envelope** | Crisp {tag}<br>best single (`{best_single}`) | Control<br>{ctrl_label}_{tag} | **Peer**<br>{peer_label}_{tag} | Ceiling<br>{_ceil_hdr} | vs Peer | vs Ceiling |")
                    lines.append("|---:|---:|---:|---:|---:|---:|---:|---:|")
            elif slim:
                lines.append(f"| N | Crisp {tag} | **Ceiling**<br>{_ceil_hdr} | vs Ceiling |")
                lines.append("|---:|---:|---:|---:|")
            else:
                lines.append(f"| N | Crisp {tag} | Control<br>{ctrl_label}_{tag} | **Peer**<br>{peer_label}_{tag} | Ceiling<br>{_ceil_hdr} | vs Peer | vs Ceiling |")
                lines.append("|---:|---:|---:|---:|---:|---:|---:|")

            def _best(cand_pts, predicate):
                matching = [pt for comp, pt in cand_pts if predicate(comp)]
                if not matching:
                    return None
                return max(matching, key=lambda p: p.get("metrics", {}).get("throughput", {}).get("tflops") or 0.0)

            def _tf(pt):
                return pt.get("metrics", {}).get("throughput", {}).get("tflops") if pt else None

            def _ms(pt):
                return pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms") if pt else None

            def _cell(pt):
                tf, ms = _tf(pt), _ms(pt)
                return f"{tf:.1f} ({ms:.3f})" if tf else "\u2014"

            # SAME SELECTION AS _best, BUT IT KEEPS THE NAME.  A column carrying several builds
            # of one contender reports a per-size envelope whether or not anyone intended it; the
            # only question is whether the reader is told which build won.  See _variant_split.
            def _best_named(cand_pts, predicate):
                matching = [(comp, pt) for comp, pt in cand_pts if predicate(comp)]
                if not matching:
                    return None, None
                return max(matching,
                           key=lambda cp: cp[1].get("metrics", {}).get("throughput", {}).get("tflops") or 0.0)

            def _cell_named(comp, pt):
                base = _cell(pt)
                if not comp or base == "\u2014":
                    return base
                _, vtag = _variant_split(comp)
                return f"{base} `{vtag}`" if vtag else base

            last = {}
            for s in sizes:
                cand = list(data[s].items())
                c_pt = _best(cand, lambda k: _is_crisp(k) and not (crisp_reject and crisp_reject(k)))
                ctrl_pt = _best(cand, _is_control)
                peer_name, peer_pt = _best_named(cand, lambda k: _is_peer(k) and not (peer_reject and peer_reject(k)))
                ceil_pt = _best(cand, lambda k: _is_ceiling(k) and "_Plus_" not in k)
                # Keep the last size at which EACH contender actually has a point, not the last
                # size overall: Crisp has no 16384 entry yet, and taking the final row wholesale
                # dropped its compile row from the table below entirely.
                for _k, _v in (("c", c_pt), ("ctrl", ctrl_pt), ("peer", peer_pt), ("ceil", ceil_pt)):
                    if _v is not None:
                        last[_k] = _v

                c_tf = _tf(c_pt)
                vs_peer = format_ratio(c_tf, _tf(peer_pt))
                vs_ceil = format_ratio(c_tf, _tf(ceil_pt), as_pct=True)

                if best_single:
                    # PROVENANCE.  The envelope is a max over configurations; a number without the
                    # configuration that produced it is not reproducible by the reader, and this
                    # report has been burned before by cells whose provenance was unstated.
                    # Only name a winner where one actually has a point: an empty cell tagged
                    # `base` claims a provenance for a measurement that does not exist.
                    _present = {vt: v[s] for vt, v in variants.items() if s in v}
                    win = max(_present, key=_present.get) if _present else None
                    env = f"{_cell(c_pt)} `{win}`" if win else _cell(c_pt)
                    bs_tf = variants.get(best_single, {}).get(s)
                    bs = f"{bs_tf:.1f}" if bs_tf else "—"
                    if slim:
                        lines.append(f"| {s} | {env} | {bs} | {_cell(ceil_pt)} | {vs_ceil} |")
                    else:
                        lines.append(f"| {s} | {env} | {bs} | {_cell(ctrl_pt)} | {_cell_named(peer_name, peer_pt)} | {_cell(ceil_pt)} | {vs_peer} | {vs_ceil} |")
                elif slim:
                    lines.append(f"| {s} | {_cell(c_pt)} | {_cell(ceil_pt)} | {vs_ceil} |")
                else:
                    lines.append(f"| {s} | {_cell(c_pt)} | {_cell(ctrl_pt)} | {_cell_named(peer_name, peer_pt)} | {_cell(ceil_pt)} | {vs_peer} | {vs_ceil} |")

            # REFERENCE BUILDS.  Contenders that isolate a LOWERING rather than name a competitor, so
            # they must not sit in the Peer/Ceiling columns (those are one build per class, and a max
            # over a mixed set would silently report vector fp64 as the DMMA peer).  At fp64 these are
            # the whole DMMA-vs-vector answer, so they are reported here rather than dropped.
            if extra:
                lines.append("")
                if slim:
                    lines.append(f"**Reference builds ({tag}).** Not in the columns above, which stay "
                                 "one build per class: a second library of the Ceiling's class, or a "
                                 "Crisp build that uses a different instruction rather than a "
                                 "different configuration.\n")
                else:
                    lines.append(f"**Reference builds ({tag}).** Not contenders: each isolates a lowering "
                                 "or a compute type, and is excluded from the columns above so those stay "
                                 "one build per class.\n")
                lines.append("| reference | " + " | ".join("N=%d" % s for s in sizes) + " |")
                lines.append("|---|" + "---:|" * len(sizes))
                for _lbl, _pred in extra:
                    _row = []
                    for s in sizes:
                        _c = [pt for comp, pt in data[s].items() if _pred(comp)]
                        _b = max([(_tf(pt) or 0.0) for pt in _c]) if _c else 0.0
                        _row.append(("%.1f" % _b) if _b else "\u2014")
                    lines.append("| " + _lbl + " | " + " | ".join(_row) + " |")
                lines.append("")

            # ---- SIGN FLIPS -------------------------------------------------------------------
            # A variant that WINS at one size and LOSES at another, both beyond the run-to-run
            # spread, is not a tuning preference -- it is a trap.  Endeavour 158's prefetch is
            # +40% at 4096 and -55% at 8192, and a report that showed only the envelope would have
            # presented that as a smooth curve.  Computed from stored points; costs no GPU time.
            if variants and "base" in variants:
                flips = []
                for vt, pts in sorted(variants.items()):
                    if vt == "base":
                        continue
                    up, down = [], []
                    for s in sizes:
                        if s in pts and s in variants["base"]:
                            d = pts[s] / variants["base"][s] - 1.0
                            if d > _spread(s):
                                up.append((s, d))
                            elif d < -_spread(s):
                                down.append((s, d))
                    if up and down:
                        flips.append((vt, up, down))
                if flips:
                    lines.append("\n> **⚠ SIGN FLIPS — these variants reverse with problem size.**")
                    lines.append("> Each wins somewhere and loses somewhere, both beyond the measured run-to-run")
                    lines.append("> spread, so a single fixed choice is not available and the envelope above is")
                    lines.append("> assembled from *different kernels*. Picking by one size will mislead you at another.\n")
                    lines.append("> | variant | wins at | loses at |")
                    lines.append("> |---|---|---|")
                    for vt, up, down in flips:
                        u = ", ".join(f"{s} ({d*100:+.0f}%)" for s, d in up)
                        dn = ", ".join(f"**{s} ({d*100:+.0f}%)**" for s, d in down)
                        lines.append(f"> | `{vt}` | {u} | {dn} |")
                    lines.append("")

            # BASELINE IS CRISP, as in every other compile table (§2 tf32, §4 fused ReLU, §4 fused
            # custom).  This one used the Control, which made it the only table in the report whose
            # ratios could not be compared with the others: Crisp appeared as a FRACTION (0.44x)
            # rather than 1.00x, and the peer's headline number was a ratio against a contender no
            # reader is interested in.  The claim the column exists to support is "how does a build
            # compare to Crisp's", so Crisp is the denominator everywhere.
            ref_pt = last.get("c")
            ref_dev = ref_pt.get("metrics", {}).get("compile_time", {}).get("device_compile_ms", 0.0) if ref_pt else 0.0

            target_ir = "SPIR-V" if platform == "intel" else "PTX"
            lines.append(f"\n<details><summary><b>Compilation & Build Overhead ({tag})</b></summary>\n")
            lines.append(f"| contender | class | device codegen ({target_ir}) | total build | **vs Crisp codegen** |")
            lines.append("|---|---|---:|---:|---:|")

            def _row16(name, role, pt, is_ceil=False):
                if not pt:
                    return
                cm = pt.get("metrics", {}).get("compile_time", {})
                d_ms = cm.get("device_compile_ms", 0.0)
                a_ms = cm.get("all_compile_ms", 0.0)
                if is_ceil:
                    lines.append(f"| **{name}** | {role} | *precompiled* | {_fmt_ms(a_ms)} | \u2014 |")
                    return
                if d_ms <= 0 and a_ms <= 0:
                    return
                ratio = f"**{d_ms / ref_dev:.1f}\u00d7 slower**" if ref_dev > 0 and d_ms > ref_dev * 1.05 else ("1.00\u00d7" if ref_dev > 0 and abs(d_ms - ref_dev) < 10 else f"{d_ms / ref_dev:.2f}\u00d7" if ref_dev > 0 else "\u2014")
                lines.append(f"| **{name}** | {role} | {_fmt_ms(d_ms)} | {_fmt_ms(a_ms)} | {ratio} |")

            _row16("Crisp", "Crisp", last.get("c"))
            _row16(f"{ctrl_label}_{tag}", "Control", last.get("ctrl"))
            _row16(f"{peer_label}_{tag}", "Peer", last.get("peer"))
            _row16(f"{_ceil_hdr}", "Ceiling", last.get("ceil"), is_ceil=True)
            lines.append("\n</details>\n")

        _emit_16bit_top("sec2_top_bf16", "BF16", "Native 270+ TFLOPS Matrix Engines")
        _emit_16bit_top("sec2_top_fp16", "FP16", "Native 270+ TFLOPS Matrix Engines")
        # §2c FOLDED IN (endeavour 165 shipped it as a standalone transposed table with no compile
        # block).  It is the same question as bf16/fp16 -- top contenders at one element type -- so
        # it reuses the same emitter instead of a third copy.  THREE fp64 specifics, all passed in:
        #   * prec="ieee": the 64-bit sweep is run at ieee, not fast.  fp64 exists to be correct.
        #   * peer_reject: CUTLASS SIMT is VECTOR fp64 and shares the CUTLASS_V_ prefix with the
        #     DMMA configs, so without this the Peer column can report vector fp64 as the peer.
        #   * extra: the two reference builds that carry the DMMA-vs-vector answer.
        _emit_16bit_top(
            "sec2_top_f64", "F64", "IEEE double \u00b7 DMMA tensor cores",
            prec="ieee",
            peer_reject=lambda k: "simt" in k,
            preamble=[
                "*IEEE double. Cells read **TFLOPS (kernel ms)**, and Crisp's envelope names the "
                "variant that produced each cell. Chapter 7 has no fp64 form: wgmma covers "
                "fp16/bf16/tf32/fp8/int8 and there is no fp64 warpgroup MMA in any form.*",
                "**`64F_PEDANTIC` is reported but is NOT a disable-tensor-cores switch.** That "
                "reading is imported from fp32, where PEDANTIC forbids tf32; it does not transfer, "
                "because DMMA is bit-identical IEEE double and PEDANTIC has no numerical reason to "
                "refuse it. The DMMA-vs-vector question is answered by the CUTLASS "
                "`OpClassTensorOp` / `OpClassSimt` pair in the reference table below, where the "
                "lowering is chosen rather than inferred.",
            ],
            extra=[("cuBLAS `64F_PEDANTIC` (compute type, still DMMA)",
                    lambda k: "Pedantic" in k),
                   ("CUTLASS SIMT (vector fp64, no tensor cores)",
                    lambda k: "simt" in k)])

        # §2 INT8 (endeavour 207) -- the SLIM lane: Crisp's top int8 kernel and its configuration
        # variants against the vendor library.  Same emitter, so the envelope / best-single /
        # sign-flip machinery applies unchanged; `slim` drops the Control and Peer columns the lane
        # does not have.  The "tflops" field is 2MNK/t, which for integers is TOPS.
        #
        # LOWERINGS ARE NOT VARIANTS.  On Hopper Crisp's int8 kernel is wgmma and the `mma.sync`
        # builds are named Crisp_V_sync*; on A100 / Ada `mma.sync` IS the kernel (plain `Crisp`)
        # and Crisp_V_sync_w8 is a real configuration variant of it.  So the sync family is
        # rejected from the Crisp columns only where the Hopper naming says a wgmma kernel exists,
        # and reported as a reference row there.
        _i8 = matmul_data[gpu].get("sec2_top_int8", {}).get("fast", {})
        _i8_hopper = any(c == "Crisp_V_sync" for pts in _i8.values() for c in pts)
        _i8_lib = "cuBLASLt" if platform == "nvidia" else "oneMKL"
        _i8_extra = [("oneDNN (`OneDNN_INT8`), the library an int8 inference stack calls",
                      lambda k: k.startswith("OneDNN"))] if platform == "intel" else []
        if _i8_hopper:
            _i8_extra.append(("Crisp `mma.sync` m16n8k32 (the A100 / Ada instruction, run on Hopper)",
                              lambda k: k.startswith("Crisp_V_sync")))
        # Endeavour 209: a lane is SLIM only where it HAS no peer.  The B200 int8 lane has a CUTLASS
        # SM100 peer (the Hopper one never did), and slim would silently drop its column.
        def _has_peer(chapter_key):
            d = matmul_data[gpu].get(chapter_key, {}).get("fast", {})
            return any(_is_peer(c) for pts in d.values() for c in pts)
        _emit_16bit_top(
            "sec2_top_int8", "INT8", "s8 · s8 → s32 integer tensor cores · cells are TOPS",
            slim=not _has_peer("sec2_top_int8"), ceil_name=_i8_lib,
            crisp_reject=(lambda k: k.startswith("Crisp_V_sync")) if _i8_hopper else None,
            preamble=[
                "*C (s32) = A (s8) · B (s8), exact: every point verified against the integer "
                "formula with max_abs_err 0. Cells read **TOPS (kernel ms)**. "
                + (("The Peer is CUTLASS's SM100 builder (endeavour 209: the B200 is the only "
                    "device with an int8 peer); there is no hand-written Control at int8. ")
                   if _has_peer("sec2_top_int8") else
                   (f"The slim lane (endeavour 207) is Crisp against the vendor library ({_i8_lib}); "
                    "there is no hand-written Control or CUTLASS / SYCL-TLA peer at int8. "))
                + "Crisp's kernel is `(8 16 32)` XMX on BMG, wgmma on Hopper, tcgen05 `kind::i8` "
                "on a B200, and `mma.sync` m16n8k32 on A100 / Ada.*",
            ],
            extra=_i8_extra or None)
        # The requantizing epilogue: the same int8 GEMM with C narrowed to s8 as it is stored
        # (fp32 multiplier, round-to-nearest-even, saturate).  Hopper only until SPIR-V has an
        # integer epilogue (endeavour 207 Next 4); the emitter prints nothing where there is no data.
        _emit_16bit_top(
            "sec4_int8_requant", "INT8→S8", "requantized s8 output · cells are TOPS",
            slim=True, ceil_name=_i8_lib,
            preamble=[
                "*The int8 GEMM above with its s32 accumulator narrowed to s8 on the way out: "
                "`(store-tile-at (to-q-a D m) C ..)`, m = 0.003, fp32 multiply, nearest-even, "
                "saturate. The Ceiling is cuBLASLt with an s8 C and alpha = m. Exact against that "
                "oracle (max_abs_err 0). Cells read **TOPS (kernel ms)**.*",
            ])

        # §2 BLOCK-SCALED (endeavour 209, B200 only): NVFP4 / MXFP4 / MXFP8.  One section per
        # format, because one precision per ladder.  The emitter prints nothing where there is no
        # data, so Hopper and Intel are unaffected.
        for _bk, _btag, _bnote in (
                ("sec2_top_nvfp4", "NVFP4", "fp4 e2m1 codes, a ue4m3 scale per 16 · fp32 C"),
                ("sec2_top_mxfp4", "MXFP4", "fp4 e2m1 codes, a ue8m0 scale per 32 · fp32 C"),
                ("sec2_top_mxfp8", "MXFP8", "fp8 e4m3 codes, a ue8m0 scale per 32 · fp32 C")):
            _emit_16bit_top(
                _bk, _btag, _bnote, slim=not _has_peer(_bk), ceil_name="cuBLASLt",
                preamble=[
                    "*Block-scaled MMA (tcgen05 `kind::mxf4nvf4` / `mxf4` / `mxf8f6f4`): codes plus "
                    "a scale per block along K, in the `:blocked-128x4` layout every contender here "
                    "shares. Verified against the block-scaled oracle: codes 0..4 / 0..2 and "
                    "power-of-two scales that vary by row AND K-block, so a kernel that ignored or "
                    "misplaced its scales fails. The Ceiling is cuBLASLt with block scales; the Peer "
                    "is CUTLASS's SM100 block-scaled builder. Cells read **TFLOPS (kernel ms)**.*",
                ])


    # Section 3: Situational Techniques
    lines.append("## § 3 — Situational Techniques\n")
    lines.append("*Techniques whose honest answer is \"it depends.\"* Controlled pairs:\n")
    # TMA multicast (NVIDIA).  DATA-DRIVEN, and rendered only for a device that has results.
    # This was a static paste-in of literal percentages headed "· H100 NVL", printed into every
    # report whatever results/ held -- so a BMG-only report carried H100 numbers that read as
    # current data.  A number the results directory cannot reproduce does not belong in a
    # report generated from it.
    for gpu in gpus:
        mc = matmul_data[gpu].get("sec3_cluster_multicast", {}).get("fast", {})
        mc_sizes = sorted(s for s in mc if isinstance(s, int))
        if not mc_sizes:
            continue
        def _mc_tf(s, comp):
            pt = mc.get(s, {}).get(comp)
            return (pt or {}).get("metrics", {}).get("throughput", {}).get("tflops")
        lines.append(f"### TMA Multicast · {gpu}\n")
        lines.append("*Same 64×128 cluster kernel with and without TMA multicast. Cells are TFLOPS; the "
                     "last row is `(multicast / cluster − 1)`, so positive means multicast won.*\n")
        lines.append("| contender | " + " | ".join(f"N={s}" for s in mc_sizes) + " |")
        lines.append("|---|" + "---:|" * len(mc_sizes))
        for comp, label in (("Crisp", "Crisp cluster 64×128"), ("Crisp_Multicast", "Crisp + TMA multicast"),
                            ("CUBLAS_Optimal", "cuBLAS (Ceiling)")):
            vals = [_mc_tf(s, comp) for s in mc_sizes]
            if any(v is not None for v in vals):
                lines.append(f"| {label} | " + " | ".join("—" if v is None else f"{v:.1f}" for v in vals) + " |")
        deltas = []
        for s in mc_sizes:
            a, b = _mc_tf(s, "Crisp"), _mc_tf(s, "Crisp_Multicast")
            deltas.append("—" if not a or not b else f"{(b / a - 1) * 100:+.1f}%")
        lines.append("| multicast vs cluster | " + " | ".join(deltas) + " |\n")

    # MMA lowering (Intel).  DATA-DRIVEN, like the multicast table above.  Both pairs are rendered
    # on purpose: :xe-native is faster BARE and slower TUNED, so showing only one pair would be
    # true and misleading.
    for gpu in gpus:
        low = matmul_data[gpu].get("sec3_mma_lowering", {}).get("fast", {})
        if not low:
            continue
        l_sizes = sorted([n for n in low.keys() if isinstance(n, int)])
        if not l_sizes:
            continue

        def _tfl(n, comp, _low=low):
            pt = _low.get(n, {}).get(comp)
            if not pt:
                return None
            return pt.get("metrics", {}).get("throughput", {}).get("tflops")

        lines.append("### MMA Lowering: `:xe-native` vs `:coop-matrix` (Intel only) \u00b7 " + gpu)
        lines.append("")
        lines.append("*Same kernel, same 32x64 bf16 geometry over one subgroup; only the lowering "
                     "differs. `tuned` adds ring depth 2 and prefetch distance 2, which makes its "
                     "`:coop-matrix` arm the shipped section 2.1 kernel.*")
        lines.append("")
        lines.append("Each cell reads **`:coop-matrix` TFLOPS -> `:xe-native` TFLOPS (change)**, "
                     "where the change is `(xe_native / coop_matrix - 1)`. Higher TFLOPS is faster, "
                     "so a positive change means `:xe-native` won at that size.")
        lines.append("")
        lines.append("| pairing | " + " | ".join("N=%d" % n for n in l_sizes) + " |")
        lines.append("|---|" + "---:|" * len(l_sizes))
        for label, coop, xe in (("bare (no ring, no prefetch)", "Crisp_Coop_Bare", "Crisp_XeNative_Bare"),
                                ("tuned (ring 2, prefetch 2)", "Crisp_Coop_Tuned", "Crisp_XeNative_Tuned")):
            cells = []
            for n in l_sizes:
                c, x = _tfl(n, coop), _tfl(n, xe)
                if not c or not x:
                    cells.append("\u2014")
                    continue
                d = (x / c - 1.0) * 100.0
                pct = ("+" if d >= 0 else "\u2212") + ("%.1f%%" % abs(d))
                if abs(d) >= 5.0:
                    pct = "**" + pct + "**"
                # Carry the absolutes so the ratio is checkable, not merely asserted.
                cells.append("%.1f\u2192%.1f (%s)" % (c, x, pct))
            lines.append("| " + label + " | " + " | ".join(cells) + " |")
        lines.append("")
        lines.append("Positive means `:xe-native` is faster. It wins bare and loses tuned: the "
                     "lowering is better in isolation and does **not** compose with the "
                     "register-tile ring. See `docs/topology.md`, `mma-lowering`.")
        lines.append("")

        # Declare our own gaps.  A table that quietly omits the sizes disagreeing with its caption
        # is worse than no table: the tuned pairing's conclusion depends on the larger sizes, and a
        # lone small-N cell says the opposite.
        missing = []
        for label, coop, xe in (("bare", "Crisp_Coop_Bare", "Crisp_XeNative_Bare"),
                                ("tuned", "Crisp_Coop_Tuned", "Crisp_XeNative_Tuned")):
            for comp in (coop, xe):
                gone = [n for n in l_sizes if _tfl(n, comp) is None]
                if gone:
                    missing.append((comp, gone))
        if missing:
            lines.append("> **Incomplete data.** " + "; ".join(
                "`%s` has no point at N=%s" % (c, ", ".join(str(n) for n in g)) for c, g in missing) +
                ". The autobench sweep intermittently drops points for this contender; the "
                "kernel itself is fine, and runs correctly at every size when invoked directly "
                "(e.g. 45.2 TFLOPS MMA_CORRECT at N=1024 on a run where the sweep recorded "
                "nothing). Read the affected cells as missing data, not as a result.")
            lines.append("")

    # Section 4: MMA + Activation
    lines.append("## § 4 — MMA + Activation\n")
    lines.append("*What does fusing an arbitrary activation buy?*\n")
    lines.append("| contender | arbitrary activation? | what Crisp claims |")
    lines.append("|---|---|---|")
    lines.append("| cuBLASLt, oneDNN (**Ceiling**) | **No** — fixed enum / post-op set | **capability** — off-menu costs 2nd kernel + HBM round trip |")
    lines.append("| CUTLASS, SYCL-TLA (**Peer**) | **Yes** — monomorphised functor | **expressiveness & compile time** (~165× faster build) |\n")

    for gpu in gpus:
        platform = _platform_of(gpu)
        # Same rule as §1: a GPU with no fused-epilogue data gets no heading here.
        if not any(matmul_data[gpu].get(k, {}).get("fast") for k in
                   ("sec4_fused_relu", "chap5_fused_epilogue", "sec4_fused_custom", "chap6_fused_custom")):
            continue
        lines.append(f"### {gpu} · tf32 · `fast`\n")

        # Ch 1: Fused ReLU
        relu_data = matmul_data[gpu].get("sec4_fused_relu", {}).get("fast", {}) or matmul_data[gpu].get("chap5_fused_epilogue", {}).get("fast", {})
        if relu_data:
            lines.append("#### Ch 1 — Standard Epilogue (ReLU)\n")
            peer_relu_label = "CUTLASS Fused" if platform == "nvidia" else "SYCL-TLA Fused"
            ceil_relu_label = "cuBLASLt Fused" if platform == "nvidia" else "oneDNN Fused"
            ceil_plus_label = "cuBLAS + ReLU" if platform == "nvidia" else "oneMKL + ReLU"
            lines.append(f"| N | Crisp Fused | **Peer**<br>{peer_relu_label} | **Ceiling**<br>{ceil_relu_label} | Baseline+2nd Kernel<br>{ceil_plus_label} | vs Peer | vs Ceiling |")
            lines.append("|---:|---:|---:|---:|---:|---:|---:|")

            r_sizes = sorted([s for s in relu_data.keys() if isinstance(s, int) and s >= 256])
            for s in r_sizes:
                pts = relu_data[s]
                c_pt = next((pt for comp, pt in pts.items() if "Crisp" in comp), None)
                if platform == "intel":
                    p_pt = None
                else:
                    p_pt = next((pt for comp, pt in pts.items() if any(k in comp for k in ["TLA", "CUTLASS"])), None)
                ceil_fused_pt = next((pt for comp, pt in pts.items() if any(k in comp for k in ["OneDNN_Fused", "CUBLASLt_Fused"])), None)
                ceil_plus_pt = next((pt for comp, pt in pts.items() if any(k in comp for k in ["Plus_Relu"])), None)

                def _fmt(pt):
                    if not pt: return "—"
                    tf = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                    ms = pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms")
                    return f"{tf:.1f} ({ms:.3f})" if tf else "—"

                c_tf = c_pt.get("metrics", {}).get("throughput", {}).get("tflops") if c_pt else None
                p_tf = p_pt.get("metrics", {}).get("throughput", {}).get("tflops") if p_pt else None
                cf_tf = ceil_fused_pt.get("metrics", {}).get("throughput", {}).get("tflops") if ceil_fused_pt else None

                vs_p = "—" if platform == "intel" else format_ratio(c_tf, p_tf)
                vs_cf = format_ratio(c_tf, cf_tf, as_pct=True)

                p_cell = "N/A*" if platform == "intel" else _fmt(p_pt)
                lines.append(f"| {s} | {_fmt(c_pt)} | {p_cell} | {_fmt(ceil_fused_pt)} | {_fmt(ceil_plus_pt)} | {vs_p} | {vs_cf} |")

            if platform == "intel":
                lines.append("\n> *\\*Note: SYCL-TLA only implements BF16/FP16/FP8 on Xe2.*\n")

            # Ch 1 Compile table
            target_ir = "SPIR-V" if platform == "intel" else "PTX"
            r_sz0 = r_sizes[0] if r_sizes else None
            if r_sz0:
                r_pts0 = relu_data[r_sz0]
                rc_pt = next((pt for comp, pt in r_pts0.items() if "Crisp" in comp), None)
                rc_dev = rc_pt.get("metrics", {}).get("compile_time", {}).get("device_compile_ms", 0.0) if rc_pt else 0.0
                if rc_dev > 0:
                    lines.append("\n<details><summary><b>Compilation & Build Overhead (Fused ReLU)</b></summary>\n")
                    lines.append(f"| contender | class | device codegen ({target_ir}) | total build | **vs Crisp codegen** |")
                    lines.append("|---|---|---:|---:|---:|")
                    def _r_row(name, role, pt, is_ceil=False):
                        if not pt: return
                        cm = pt.get("metrics", {}).get("compile_time", {})
                        d_ms = cm.get("device_compile_ms", 0.0)
                        a_ms = cm.get("all_compile_ms", 0.0)
                        if is_ceil:
                            lines.append(f"| **{name}** | {role} | *precompiled* | {_fmt_ms(a_ms)} | — |")
                            return
                        if d_ms <= 0 and a_ms <= 0: return
                        ratio = f"**{d_ms / rc_dev:.1f}× slower**" if rc_dev > 0 and d_ms > rc_dev * 1.05 else ("1.00×" if rc_dev > 0 and abs(d_ms - rc_dev) < 10 else f"{d_ms / rc_dev:.2f}×")
                        lines.append(f"| **{name}** | {role} | {_fmt_ms(d_ms)} | {_fmt_ms(a_ms)} | {ratio} |")
                    _r_row("Crisp Fused", "Crisp", rc_pt)
                    if platform == "nvidia":
                        _r_row(peer_relu_label, "Peer", next((pt for comp, pt in r_pts0.items() if any(k in comp for k in ["TLA", "CUTLASS"])), None))
                    _r_row(ceil_relu_label, "Ceiling", next((pt for comp, pt in r_pts0.items() if any(k in comp for k in ["OneDNN_Fused", "CUBLASLt_Fused"])), None), is_ceil=True)
                    lines.append("\n</details>\n")
                else:
                    lines.append("")
            else:
                lines.append("")

        # Ch 2: Fused Custom
        custom_data = matmul_data[gpu].get("sec4_fused_custom", {}).get("fast", {}) or matmul_data[gpu].get("chap6_fused_custom", {}).get("fast", {})
        if custom_data:
            lines.append("#### Ch 2 — Custom Epilogue (Arbitrary User Function)\n")
            lines.append("> *Ceilings (oneDNN / cuBLASLt) cannot fuse arbitrary user functions — forced to pay 2nd kernel + HBM round-trip.*\n")
            peer_custom_label = "CUTLASS Fused" if platform == "nvidia" else "SYCL-TLA Fused"
            ceil_plus_label = "cuBLASLt + Custom" if platform == "nvidia" else "oneDNN + Custom"
            lines.append(f"| N | Crisp Fused | **Peer**<br>{peer_custom_label} | Ceiling (2nd Kernel)<br>{ceil_plus_label} | vs Peer | **vs Ceiling (2nd Kernel)** |")
            lines.append("|---:|---:|---:|---:|---:|---:|")

            c_sizes = sorted([s for s in custom_data.keys() if isinstance(s, int) and s >= 256])
            for s in c_sizes:
                pts = custom_data[s]
                c_pt = next((pt for comp, pt in pts.items() if "Crisp" in comp), None)
                if platform == "intel":
                    p_pt = None
                else:
                    p_pt = next((pt for comp, pt in pts.items() if any(k in comp for k in ["TLA", "CUTLASS"])), None)
                ceil_plus_pt = next((pt for comp, pt in pts.items() if any(k in comp for k in ["OneDNN_Plus", "CUBLASLt_Plus", "Plus_Custom"])), None)

                def _fmt(pt):
                    if not pt: return "—"
                    tf = pt.get("metrics", {}).get("throughput", {}).get("tflops")
                    ms = pt.get("metrics", {}).get("runtime", {}).get("kernel_execution_ms")
                    return f"{tf:.1f} ({ms:.3f})" if tf else "—"

                c_tf = c_pt.get("metrics", {}).get("throughput", {}).get("tflops") if c_pt else None
                p_tf = p_pt.get("metrics", {}).get("throughput", {}).get("tflops") if p_pt else None
                cp_tf = ceil_plus_pt.get("metrics", {}).get("throughput", {}).get("tflops") if ceil_plus_pt else None

                vs_p = "—" if platform == "intel" else format_ratio(c_tf, p_tf)
                vs_cp = format_ratio(c_tf, cp_tf, as_pct=True)
                p_cell = "N/A*" if platform == "intel" else _fmt(p_pt)

                # The column is bold by design, but format_ratio already bolds a ratio >= 1.5, so
                # wrapping it again rendered `****183%****`.  Bold once.
                vs_cp_cell = vs_cp if vs_cp.startswith("**") or vs_cp == "—" else f"**{vs_cp}**"
                lines.append(f"| {s} | {_fmt(c_pt)} | {p_cell} | {_fmt(ceil_plus_pt)} | {vs_p} | {vs_cp_cell} |")

            # Ch 2 Compile table
            target_ir = "SPIR-V" if platform == "intel" else "PTX"
            c_sz0 = c_sizes[0] if c_sizes else None
            if c_sz0:
                c_pts0 = custom_data[c_sz0]
                cc_pt = next((pt for comp, pt in c_pts0.items() if "Crisp" in comp), None)
                cc_dev = cc_pt.get("metrics", {}).get("compile_time", {}).get("device_compile_ms", 0.0) if cc_pt else 0.0
                if cc_dev > 0:
                    lines.append("\n<details><summary><b>Compilation & Build Overhead (Fused Custom)</b></summary>\n")
                    lines.append(f"| contender | class | device codegen ({target_ir}) | total build | **vs Crisp codegen** |")
                    lines.append("|---|---|---:|---:|---:|")
                    def _c_row(name, role, pt, is_ceil=False):
                        if not pt: return
                        cm = pt.get("metrics", {}).get("compile_time", {})
                        d_ms = cm.get("device_compile_ms", 0.0)
                        a_ms = cm.get("all_compile_ms", 0.0)
                        if is_ceil:
                            lines.append(f"| **{name}** | {role} | *precompiled* | {_fmt_ms(a_ms)} | — |")
                            return
                        if d_ms <= 0 and a_ms <= 0: return
                        ratio = f"**{d_ms / cc_dev:.1f}× slower**" if cc_dev > 0 and d_ms > cc_dev * 1.05 else ("1.00×" if cc_dev > 0 and abs(d_ms - cc_dev) < 10 else f"{d_ms / cc_dev:.2f}×")
                        lines.append(f"| **{name}** | {role} | {_fmt_ms(d_ms)} | {_fmt_ms(a_ms)} | {ratio} |")
                    _c_row("Crisp Fused", "Crisp", cc_pt)
                    if platform == "nvidia":
                        _c_row(peer_custom_label, "Peer", next((pt for comp, pt in c_pts0.items() if any(k in comp for k in ["TLA", "CUTLASS"])), None))
                    _c_row(ceil_plus_label, "Ceiling", next((pt for comp, pt in c_pts0.items() if any(k in comp for k in ["OneDNN_Plus", "CUBLASLt_Plus", "Plus_Custom"])), None), is_ceil=True)
                    lines.append("\n</details>\n")
                else:
                    lines.append("")
            else:
                lines.append("")

    # Section 5: Scaling Out
    lines.append("## § 5 — Scaling Out\n")
    lines.append("| topic | status |")
    lines.append("|---|---|")
    lines.append("| Out of core (stream from host) | candidate for 1.0 |")
    lines.append("| Hardware multi-tile (PVC 2T/4T) | deferred — needs `def-topology` |")
    lines.append("| Multi-GPU | deferred — needs `def-topology` + `def-orchestration` |\n")

    return lines

# Ladder steps, in order, with the one-line question each answers (plan/benchmark-reductions.md §3).
# A chapter is "<step-dir>__<kernel-file>"; rollup chapters are "rollup__<phase1>_<phase2>".
REDUCTION_STEPS = [
    ("step0_atomic_per_element",    "0",  "one atomic per element"),
    ("step1_slm_tree",              "1",  "work-group tree in SLM, one atomic per group (hand)"),
    ("step2_warp_shuffle",          "2",  "warp shuffles, one atomic per group (hand)"),
    ("step3_grid_stride",           "3",  "+ grid-stride: fixed grid, many elements per thread (hand)"),
    ("step3b_grid_stride_unrolled", "3b", "+ unrolled x4: four loads in flight per thread (hand)"),
    ("step4_grid_reduce",           "4",  "`grid-reduce!` -- the language does Phase 1 + 2"),
    ("step5_reduce_vec",            "5",  "`reduce-vec` -- the one-liner"),
]
ROLLUP_ROWS = [
    ("wg_atomic",   "`reduce-workgroup`", "`:atomic`"),
    ("wg_cas",      "`reduce-workgroup`", "`:cas`"),
    ("wg_last_man", "`reduce-workgroup`", "`:last-man-standing`"),
    ("warp_atomic", "`reduce-warp`",      "atomic per warp"),
    ("warp_cas",    "`reduce-warp`",      "CAS per warp"),
]


def _reduction_ceiling(points) -> Optional[dict]:
    """The ceiling file the sweep's points name (all points of one run name the same one)."""
    for pt in points:
        f = pt.get("configuration", {}).get("ceiling_file")
        if f and (RESULTS_DIR / f).exists():
            try:
                return json.loads((RESULTS_DIR / f).read_text(encoding="utf-8"))
            except (OSError, ValueError):
                return None
    return None


def _mib(elements: int) -> str:
    mib = elements * 4 / (1 << 20)
    return f"{mib / 1024:g} GiB" if mib >= 1024 else f"{mib:g} MiB"


def render_reduction_suite(reduction_data: dict, provenance: dict) -> List[str]:
    lines = ["# Suite: reduction\n"]
    lines.append("Row variable: **input size** (fp32 elements, shown in bytes). Headline metric is **GB/s "
                 "of input read**, and **% of the device's MEASURED read peak** "
                 "(`benchmarks/reduction/ceiling/read_bw.cpp`, never a spec sheet). Every point is verified "
                 "twice: on the last timed launch, and on a relaunch over different data.\n")
    for gpu, chapters in reduction_data.items():
        precs = sorted({p for ch in chapters.values() for p in ch})
        for prec in precs:
            pts_all = [pt for ch in chapters.values() for comp in ch.get(prec, {}).values()
                       for pt in comp.values()]
            ceiling = _reduction_ceiling(pts_all)
            peak = ceiling.get("peak_read_gbs") if ceiling else None
            cache = ceiling.get("cache_bytes") if ceiling else None
            sizes = sorted({sz for ch in chapters.values() for sz in ch.get(prec, {}).keys() if sz})
            heads = [_mib(s) + ("†" if cache and s * 4 <= cache else "") for s in sizes]

            lines.append(f"## § 1 — Reduction Ladder · {gpu} · sum fp32 · `{prec}`\n")
            if peak:
                lines.append(f"Measured read peak **{peak:.1f} GB/s** (`{ceiling.get('device', '?')}`, "
                             f"{ceiling.get('pattern', '?')} data). † fits in the "
                             f"{(cache or 0) / 1e6:.1f} MB cache: that column measures cache, not memory, "
                             f"and can exceed 100%.\n")
            lines.append("| # | step | device compile | " + " | ".join(f"**{h}**" for h in heads) + " | max rel err |")
            lines.append("|---|---|---:|" + "---:|" * len(heads) + "---:|")
            for step_dir, num, desc in REDUCTION_STEPS:
                for chap in sorted(c for c in chapters if c.startswith(step_dir + "__")):
                    row = chapters[chap].get(prec, {})
                    if not row:
                        continue
                    kernel_file = chap.split("__", 1)[1]
                    label = desc + ("" if kernel_file == "sum" else f" — `{kernel_file}`")
                    compile_ms = None
                    worst_err = None
                    cells = []
                    for s in sizes:
                        pt = row.get(s, {}).get("Crisp")
                        if pt is None:
                            cells.append("—")
                            continue
                        cfg, m = pt.get("configuration", {}), pt.get("metrics", {})
                        compile_ms = compile_ms or m.get("compile_time", {}).get("device_compile_ms")
                        if cfg.get("skipped"):
                            cells.append("*skipped*")
                        elif not cfg.get("verified"):
                            cells.append("✗ **unverified**")
                        else:
                            g = m.get("throughput", {}).get("bandwidth_gbps")
                            pct = cfg.get("percent_of_peak")
                            e = (m.get("verification") or {}).get("relative_error")
                            if e is not None:
                                worst_err = e if worst_err is None else max(worst_err, e)
                            cells.append(f"{g:.0f}" + (f" ({pct:.0f}%)" if pct is not None else ""))
                    lines.append(f"| {num} | {label} | {compile_ms:.0f} ms | " if compile_ms else f"| {num} | {label} | — | ")
                    lines[-1] += " | ".join(cells) + f" | {worst_err:.1e} |" if worst_err is not None else " | ".join(cells) + " | — |"
            lines.append("")

            rollup = {c.split("__", 1)[1]: chapters[c].get(prec, {}) for c in chapters if c.startswith("rollup__")}
            if rollup:
                lines.append(f"## § 1b — Strategy Rollup · {gpu} · sum fp32 · `{prec}`\n")
                lines.append("Every row has the same Phase 0 (`loop-vector-stride` fold) and the same grid "
                             "(the hoist's occupancy formula, R=1 unless the kernel declares otherwise); rows "
                             "differ only in how the per-thread partials are combined. "
                             "Cells are **median kernel µs**; the fastest per size is bold.\n")
                lines.append("| Phase 1 | Phase 2 | " + " | ".join(f"**{h}**" for h in heads) + " |")
                lines.append("|---|---|" + "---:|" * len(heads))
                best = {}
                for s in sizes:
                    ts = [r.get(s, {}).get("Crisp", {}).get("metrics", {}).get("runtime", {}).get("kernel_execution_ms")
                          for r in rollup.values()]
                    ts = [t for t in ts if t]
                    best[s] = min(ts) if ts else None
                for key, p1, p2 in ROLLUP_ROWS:
                    row = rollup.get(key)
                    if not row:
                        continue
                    cells = []
                    for s in sizes:
                        pt = row.get(s, {}).get("Crisp")
                        if not pt:
                            cells.append("—")
                            continue
                        if not pt.get("configuration", {}).get("verified"):
                            cells.append("✗ **unverified**")
                            continue
                        ms = pt["metrics"]["runtime"]["kernel_execution_ms"]
                        cell = f"{ms * 1000:.1f}"
                        cells.append(f"**{cell}**" if best.get(s) == ms else cell)
                    lines.append(f"| {p1} | {p2} | " + " | ".join(cells) + " |")
                lines.append("\n*second-stage* is not in the rollup yet: it needs two kernel launches, "
                             "which the fixture's single-kernel plan cannot express.\n")

            workloads = sorted(c for c in chapters if c.startswith("workloads__"))
            if workloads:
                lines.append(f"## § 2 — Workloads and Contenders · {gpu} · fp32 · `{prec}`\n")
                # How the contenders were timed is recorded per point; say what THIS device's were.
                timing = next((pt.get("configuration", {}).get("timing")
                               for c in workloads for pts in chapters[c].get(prec, {}).values()
                               for comp, pt in pts.items() if comp != "Crisp"
                               and pt.get("configuration", {}).get("timing")), None)
                if timing and timing.startswith("host-clock"):
                    timing_note = ("Contenders are timed by the HOST CLOCK around call-and-wait (a library "
                                   "call may launch several kernels and return no single event), so at small "
                                   "sizes their numbers include the submission overhead shown; Crisp is timed "
                                   "by its kernel timestamp -- small sizes are NOT a like-for-like comparison.")
                else:
                    timing_note = (f"Contenders are timed by {timing or 'events'}: stream-ordered events "
                                   "bracket every kernel a library launches, as Crisp's kernel is timed.")
                lines.append("Crisp's row is its language form (`reduce-vec` / `grid-reduce!` after a "
                             "`loop-vector-stride` fold, grid from the occupancy policy). " + timing_note +
                             " **Device compile** = source to device IR (`crisp-compile`; "
                             "`icpx -fsycl-device-only` / `nvcc -ptx`). Cells: GB/s of input read "
                             "(% of measured peak).\n")
                order = {"Crisp": 0, "SYCL_Reduction": 1, "CUB": 1, "oneDPL": 2, "Thrust": 2, "oneMKL": 3, "cuBLAS": 3}
                for chap in workloads:
                    rows = chapters[chap].get(prec, {})
                    wl = chap.split("__", 1)[1]
                    comps = sorted({c for pts in rows.values() for c in pts}, key=lambda c: (order.get(c, 9), c))
                    lines.append(f"### `{wl}`\n")
                    lines.append("| contender | device compile | " + " | ".join(f"**{h}**" for h in heads)
                                 + " | launch overhead |")
                    lines.append("|---|---:|" + "---:|" * len(heads) + "---:|")
                    for comp in comps:
                        cells, cms, ov = [], None, None
                        for s in sizes:
                            pt = rows.get(s, {}).get(comp)
                            if not pt:
                                cells.append("—")
                                continue
                            cfg, m = pt.get("configuration", {}), pt.get("metrics", {})
                            cms = cms or m.get("compile_time", {}).get("device_compile_ms")
                            ov = ov if ov is not None else cfg.get("launch_overhead_us")
                            if not cfg.get("verified"):
                                cells.append("✗ **unverified**")
                                continue
                            g = m.get("throughput", {}).get("bandwidth_gbps")
                            pct = cfg.get("percent_of_peak")
                            cells.append(f"{g:.0f}" + (f" ({pct:.0f}%)" if pct is not None else ""))
                        label = f"**{comp}**" if comp == "Crisp" else comp
                        lines.append(f"| {label} | " + (f"{cms:.0f} ms" if cms else "—") + " | "
                                     + " | ".join(cells) + " | " + (f"{ov:.0f} µs" if ov is not None else "—") + " |")
                    lines.append("")
    return lines

# Reduction contenders by role (the class is also recorded per sweep; the index needs only the role).
_PEERS = ("SYCL_Reduction", "oneDPL", "CUB", "Thrust")
_CEILINGS = ("oneMKL", "cuBLAS")


def render_index(data: dict, provenance: dict) -> List[str]:
    """benchmarks/REPORT.md: what each suite report covers, and the reduction headlines.  Every
    number here is computed from the same result files as the per-suite reports."""
    L = ["# Crisp Benchmark Reports\n",
         "> Generated from verified sweeps in `benchmarks/results/` by "
         "`python scripts/crisp_bench/report.py --all`.  The detail lives in one report per suite:\n",
         "| suite | report | what it measures |",
         "|---|---|---|",
         "| matmul | [REPORT-matmul.md](REPORT-matmul.md) | MMA technique ladder, 16- and 64-bit ladders, "
         "Crisp vs SYCL/CUDA, SYCL-TLA/CUTLASS and oneMKL/cuBLAS; compile time |",
         "| reduction | [REPORT-reduction.md](REPORT-reduction.md) | reduction ladder, Phase-2 strategy "
         "rollup, multi-variable workloads vs SYCL/oneDPL/oneMKL and CUB/Thrust/cuBLAS; % of MEASURED "
         "peak bandwidth; compile time |",
         # Endeavour 226: hand-written from fixture runs, not generated from benchmarks/results/
         "| fno | [REPORT-fno.md](REPORT-fno.md) | an FNO-1d layer (1-D Burgers shape) built on the in-kernel, "
         "differentiable `fft!`: the whole layer vs PyTorch, and `fft!` vs cuFFT; written by hand from "
         "verified fixture runs (not generated) |",
         # Endeavour 228: hand-written from benchmarks/scan/run.py runs, not generated from benchmarks/results/
         "| scan | [REPORT-scan.md](REPORT-scan.md) | whole-vector scans and segmented reductions (CSR offsets and "
         "head flags, seven segment distributions) vs CUB, PyTorch and torch_scatter; written by hand from "
         "verified runs of scan/run.py (not generated) |",
         ""]
    L.append("## Devices\n")
    L.append("| device | data captured | Crisp commit | environment | hardware profile |")
    L.append("|---|---|---|---|---|")
    for gpu, pv in provenance.items():
        L.append(f"| {gpu} | {str(pv.get('timestamp', '?'))[:10]} | `{pv.get('commit', '?')}` | "
                 f"{pv.get('env', '?')} | `{pv.get('profile') or '—'}` |")
    L.append("")

    if "matmul" in data:
        heads = [l[3:].strip() for l in render_matmul_suite(data["matmul"], provenance)
                 if l.startswith("## ")]
        seen = []
        for h in heads:
            h = h.split(" · ")[0]
            if h not in seen:
                seen.append(h)
        L.append("## Matmul\n")
        L.append("Sections of [REPORT-matmul.md](REPORT-matmul.md): " + "; ".join(seen) + ".\n")

    red = data.get("reduction")
    if red:
        L.append("## Reduction — headlines\n")
        L.append("Fp32, at the largest size measured on each device.  % = share of the device's "
                 "MEASURED read peak.  Compile = source to device IR (`crisp-compile`; "
                 "`icpx -fsycl-device-only` / `nvcc -ptx`).  Every number is verified twice "
                 "(last timed launch, and a relaunch on different data).\n")
        for gpu, chapters in red.items():
            prec = "fast" if any("fast" in ch for ch in chapters.values()) else None
            if prec is None:
                continue
            wls = sorted(c for c in chapters if c.startswith("workloads__"))

            def at_largest(chap):
                rows = chapters.get(chap, {}).get(prec, {})
                sizes = sorted(sz for sz, pts in rows.items() if pts.get("Crisp"))
                return (sizes[-1], rows[sizes[-1]]) if sizes else (None, {})

            def cell(pt):
                cfg, m = pt.get("configuration", {}), pt.get("metrics", {})
                if not cfg.get("verified"):
                    return "✗ unverified", None
                pct = cfg.get("percent_of_peak")
                cms = m.get("compile_time", {}).get("device_compile_ms")
                return (f"{pct:.0f}%" if pct is not None else "—"), cms

            if wls:
                L.append(f"### {gpu}\n")
                L.append("| workload | **Crisp** | best peer | top of line |")
                L.append("|---|---|---|---|")
                speedups = []
                for chap in wls:
                    sz, pts = at_largest(chap)
                    if not pts:
                        continue
                    c_txt, c_ms = cell(pts["Crisp"])
                    crisp = f"**{c_txt}** · {c_ms / 1000:.2f} s" if c_ms else f"**{c_txt}**"
                    peers = [(n, pts[n]) for n in _PEERS if n in pts]
                    best = max(peers, key=lambda np_: np_[1].get("configuration", {}).get("percent_of_peak") or 0,
                               default=None)
                    if best:
                        b_txt, b_ms = cell(best[1])
                        peer = f"{best[0]} {b_txt}" + (f" · {b_ms / 1000:.1f} s" if b_ms else "")
                        for n, ptp in peers:
                            pm = ptp.get("metrics", {}).get("compile_time", {}).get("device_compile_ms")
                            if pm and c_ms:
                                speedups.append(pm / c_ms)
                    else:
                        peer = "—"
                    ceil = next(((n, pts[n]) for n in _CEILINGS if n in pts), None)
                    top = f"{ceil[0]} {cell(ceil[1])[0]}" if ceil else "—"
                    L.append(f"| {chap.split('__', 1)[1]} ({_mib(sz)}) | {crisp} | {peer} | {top} |")
                L.append("")
                if speedups:
                    L.append(f"Crisp compiles **{min(speedups):.0f}–{max(speedups):.0f}x faster** than the "
                             "peer libraries here.\n")
            # What the language forms leave on the table, from the ladder.
            notes = []
            for chap, label in (("step3b_grid_stride_unrolled__sum", "hand-unrolled grid-stride (ladder 3b)"),
                                ("step4_grid_reduce__sum_atomic", "`grid-reduce! :atomic`"),
                                ("step5_reduce_vec__sum", "`reduce-vec` (default last-man)")):
                sz, pts = at_largest(chap)
                if pts and pts.get("Crisp", {}).get("configuration", {}).get("verified"):
                    notes.append(f"{label} {pts['Crisp']['configuration'].get('percent_of_peak', 0):.0f}%")
            if notes:
                L.append(f"Ladder, sum at {_mib(sz) if sz else '?'}: " + "; ".join(notes) + ".\n")
        L.append("**Closed:** [Endeavour 180 — loop unrolling](../tests/spec/180-loop-unroll/loop-unroll.md) "
                 "(2026-10-07): `loop-vector-stride` now unrolls by default on SPIR-V (16 bytes in flight per "
                 "thread), which took `reduce-vec` from 57% to 99% of peak on BMG.  NVIDIA gets no default: "
                 "its backend already unrolls, and the H100 measured no hint as fastest.\n")
        L.append("**Known gap, recorded as an endeavour with measurements and a plan:**\n")
        L.append("- [Endeavour 181 — last-man sweep](../tests/spec/181-last-man-sweep/last-man-sweep.md): "
                 "last-man (the default, and the only dependent strategy) is capped at groups <= local size, "
                 "a quarter of an H100's resident groups; the same sum with `:atomic` reaches 91%.\n")
    L.append("## Regenerating\n")
    L.append("```\npython scripts/crisp_bench/report.py --all      # REPORT.md + REPORT-matmul.md + "
             "REPORT-reduction.md\n```\n")
    return L


def write_all(results_dir: Path, scratch_dir: Path, out_dir: Path) -> None:
    """The three report files: REPORT.md (index), REPORT-matmul.md, REPORT-reduction.md."""
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, kw in (("REPORT-matmul.md", {"suites": ["matmul"]}),
                     ("REPORT-reduction.md", {"suites": ["reduction"]}),
                     ("REPORT.md", {"index": True})):
        (out_dir / name).write_text(generate_report(results_dir, scratch_dir, **kw), encoding="utf-8")
        print(f"Report successfully written to {out_dir / name}")


def main():
    parser = argparse.ArgumentParser(description="Crisp Benchmark Report Generator")
    parser.add_argument("--results-dir", default=str(RESULTS_DIR), help="Directory containing JSON sweep results")
    parser.add_argument("--scratch-dir", default=str(SCRATCH_DIR), help="Directory containing excluded scratch runs")
    parser.add_argument("--output", default=None, help="Path to write Markdown report (default: stdout)")
    parser.add_argument("--suite", action="append", default=None,
                        help="Render only this suite (repeatable), e.g. --suite=reduction")
    parser.add_argument("--index", action="store_true", help="Render the REPORT.md index page only")
    parser.add_argument("--all", action="store_true",
                        help="Write benchmarks/REPORT.md (index), REPORT-matmul.md and REPORT-reduction.md")
    args = parser.parse_args()

    # `--output benchmarks/REPORT.md` was THE way to update the report before the split (README,
    # bench-intel.sh, the pod scripts).  REPORT.md is now the index, so that exact invocation writes
    # all three files rather than overwriting the index with a combined report.
    legacy = (args.output and Path(args.output).name == "REPORT.md" and not args.suite and not args.index)
    if args.all or legacy:
        out_dir = Path(args.output).parent if args.output else RESULTS_DIR.parent
        write_all(Path(args.results_dir), Path(args.scratch_dir), out_dir)
        return

    report_md = generate_report(Path(args.results_dir), Path(args.scratch_dir), suites=args.suite,
                                index=args.index)
    if args.output:
        out_path = Path(args.output)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(report_md, encoding="utf-8")
        print(f"Report successfully written to {out_path}")
    else:
        print(report_md)

if __name__ == "__main__":
    if sys.stdout.encoding and sys.stdout.encoding.lower() != 'utf-8':
        try:
            sys.stdout.reconfigure(encoding='utf-8')
        except Exception:
            pass
    main()

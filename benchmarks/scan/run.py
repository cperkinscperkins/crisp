"""Scan and segmented-reduction benchmark (endeavour 228, step 6).

    python benchmarks/scan/run.py --platform intel|nvidia [--log2n 20,24] [--groups 132,264,...]
                                  [--iters 20] [--contenders crisp,cub,torch] [--out DIR]

Workloads (each over the SAME data files, read by every contender):
  scan_f32        inclusive sum, float32           Crisp scan-vec      | CUB DeviceScan::InclusiveSum | torch.cumsum
  scan_u32_excl   exclusive sum, uint32            Crisp scan-vec :exclusive | CUB ExclusiveSum      | torch cumsum - x
  seg_csr/<dist>  segment sums over CSR offsets    Crisp reduce-segments (each :strategy)
                                                   | CUB DeviceSegmentedReduce::Sum | torch.segment_reduce, torch_scatter.segment_csr
  seg_flags/<dist> segment sums, segments marked by head flags
                                                   Crisp reduce-segments-by-flags (uchar flags)
                                                   | CUB DeviceReduce::ReduceByKey (uint32 keys: CUB's API wants keys)
                                                   | torch_scatter.segment_coo (int64 index), torch index_add_
Distributions (segment lengths, as in the BMG real-size runs): uniform1, uniform32, uniform1000, powerlaw, giant.

Exactness.  float values are 0.0 or 1.0, so every partial sum is an integer <= 2^24 and exact in float32 in ANY
order: every output is compared BYTE FOR BYTE with the host reference, for both of the Crisp fixture's readbacks
(the timed launches, and a relaunch).  uint values are 0..7 (exact mod 2^32).

Timing.  Kernel time only, median of --iters after warmups: the Crisp fixture's events around cuLaunchKernel /
the L0 timestamp; cudaEvents around the CUB call (temporary storage allocated beforehand) and the torch call.
Crisp is swept over --groups and the best is reported with the group count that won (provenance).

Pure Python + the array module (no numpy needed for Crisp); torch is imported only when its contender runs.
Results: <out>/results.jsonl (one line per measurement) and <out>/summary.md.
"""
import argparse, array, itertools, json, os, platform as _platform, random, shutil, statistics, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(REPO / "scripts"))
from crisp_bench import metacrisp as mc          # noqa: E402
from crisp_bench import reduction as red         # noqa: E402

DISTS = ["uniform1", "uniform32", "uniform1000", "powerlaw", "giant"]
STRATS = ["thread", "warp", "workgroup", "flat", "auto"]
LOCAL = 256

PRELUDE = """(def-type f-vec  (vector float :address-space :global :align :compact))
(def-type u-vec  (vector uint :address-space :global :align :compact))
(def-type b-vec  (vector uchar :address-space :global :align :compact))
(def-type u-cell (cell uint :address-space :global))
;; associative, NOT commutative: the later operand wins unless it is 0 (the identity) -- an order check
(def-function last-nonzero (a b)
  (declare #'(uint uint => uint))
  (if (!= b 0u) b a))
"""
KERNELS = {   # name: (source body, workload)
    "scan_f": ("""(def-kernel scan_f (vals &out out)
  (declare #'(f-vec &out f-vec => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (scan-vec #'+ vals 0.0 out))""", "scan_f32"),
    "scan_ux": ("""(def-kernel scan_ux (vals &out out)
  (declare #'(u-vec &out u-vec => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (scan-vec #'+ vals 0u out :exclusive))""", "scan_u32_excl"),
    # correctness only (no contender): the order of every level -- lane, round, warp, workgroup -- shows
    "scan_lnz": ("""(def-kernel scan_lnz (vals &out out)
  (declare #'(u-vec &out u-vec => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (scan-vec #'last-nonzero vals 0u out :exclusive))""", "scan_lnz_excl"),
    "scan_lnzr": ("""(def-kernel scan_lnzr (vals &out out)
  (declare #'(u-vec &out u-vec => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (scan-vec #'last-nonzero vals 0u out :reverse t))""", "scan_lnz_rev"),
    **{f"seg_{s}": (f"""(def-kernel seg_{s} (vals offs &out out)
  (declare #'(f-vec u-vec &out f-vec => nil) (global-size :set-to 1024) (local-size :set-to {{L}}))
  (reduce-segments #'+ vals offs 0.0 out :strategy :{s}))""", "seg_csr") for s in STRATS},
    "flags": ("""(def-kernel flags (vals flags &out out cnt)
  (declare #'(f-vec b-vec &out f-vec u-cell => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (reduce-segments-by-flags #'+ vals flags 0.0 out :count cnt))""", "seg_flags"),
    # correctness only: a non-commutative fold per flagged segment, and the offsets the flags give
    "flags_lnz": ("""(def-kernel flags_lnz (vals flags &out out cnt)
  (declare #'(u-vec b-vec &out u-vec u-cell => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (reduce-segments-by-flags #'last-nonzero vals flags 0u out :count cnt))""", "seg_flags_lnz"),
    "flags_offs": ("""(def-kernel flags_offs (flags &out out cnt)
  (declare #'(b-vec &out u-vec u-cell => nil) (global-size :set-to 1024) (local-size :set-to {L}))
  (offsets-from-flags flags out cnt))""", "seg_flags_offs"),
}


def log(*a):
    print(*a, flush=True)


# ----------------------------------------------------------------------------------------------- data

def hbits(i, seed):
    return ((i * 2654435761) + seed * 0x9E3779B9) & 0xFFFFFFFF


def lengths_for(dist, n):
    """Segment lengths summing to at most N (as segsize/run.py; the tail past offsets[S] is in no segment)."""
    rnd = random.Random(228)
    if dist.startswith("uniform"):
        L = int(dist[7:])
        return [L] * (n // L)
    if dist == "powerlaw":            # heavy tail, ~1 in 5 empty
        out, tot = [], 0
        while True:
            l = 0 if rnd.random() < 0.2 else min(int(1.0 / (max(rnd.random(), 1e-9) ** 1.6)), 50000)
            if tot + l > n:
                return out
            out.append(l); tot += l
    if dist == "giant":               # one segment of N/2 among segments of 3
        k = (n // 2) // 3
        return [3] * (k // 2) + [n // 2] + [3] * (k - k // 2)
    raise ValueError(dist)


class Data:
    """Every input file and every host reference, for one N.  References are BYTES (exact data)."""

    def __init__(self, n, d: Path):
        self.n, self.d = n, d
        d.mkdir(parents=True, exist_ok=True)
        t0 = time.time()
        ones = [(hbits(i, 1) >> 31) & 1 for i in range(n)]
        self.vals_f = d / "vals_f32.bin"
        array.array("f", ones).tofile(open(self.vals_f, "wb"))
        pre = [0] + list(itertools.accumulate(ones))          # pre[i] = sum of ones[0:i]
        self.ref = {"scan_f32": array.array("f", pre[1:]).tobytes()}
        u = [hbits(i, 1) >> 29 for i in range(n)]
        self.vals_u = d / "vals_u32.bin"
        array.array("I", u).tofile(open(self.vals_u, "wb"))
        self.ref["scan_u32_excl"] = array.array("I", [x & 0xFFFFFFFF for x in itertools.accumulate([0] + u[:-1])]).tobytes()
        lnz = lambda a, b: b if b != 0 else a
        self.ref["scan_lnz_excl"] = array.array("I", list(itertools.accumulate([0] + u[:-1], lnz))).tobytes()
        self.ref["scan_lnz_rev"] = array.array("I", list(itertools.accumulate(u[::-1], lnz))[::-1]).tobytes()
        self.seg = {}
        for dist in DISTS:
            ls = lengths_for(dist, n)
            offs = [0] + list(itertools.accumulate(ls))
            S, covered = len(ls), offs[-1]
            of = d / f"offs_{dist}.bin"
            array.array("I", offs).tofile(open(of, "wb"))
            ref = array.array("f", [pre[offs[s + 1]] - pre[offs[s]] for s in range(S)]).tobytes()
            # flags form: element 0 always heads; an EMPTY segment cannot be flagged, and the elements past
            # offsets[S] belong to the last segment.  So the flags workload uses its OWN segmentation: the
            # non-empty segments, the last one extended to N.  Its reference is computed from that.
            nz = [o for s, o in enumerate(offs[:-1]) if offs[s + 1] > o]
            fl = bytearray(n)
            for o in nz:
                fl[o] = 1
            ff = d / f"flags_{dist}.bin"
            ff.write_bytes(bytes(fl))
            heads = nz + [n]
            fref = array.array("f", [pre[heads[k + 1]] - pre[heads[k]] for k in range(len(nz))]).tobytes()
            lnzref = array.array("I", [next((u[i] for i in range(heads[k + 1] - 1, heads[k] - 1, -1) if u[i]), 0)
                                       for k in range(len(nz))]).tobytes()
            offref = array.array("I", heads).tobytes()
            keys = d / f"keys_{dist}.bin"     # uint32 segment id per element, for CUB ReduceByKey / segment_coo
            ka = array.array("I", bytes(4 * n))
            k = -1
            hs = set(nz)
            for i in range(n):
                if i in hs:
                    k += 1
                ka[i] = k
            ka.tofile(open(keys, "wb"))
            self.seg[dist] = dict(S=S, covered=covered, offs=of, ref=ref, flags=ff, keys=keys,
                                  fS=len(nz), fref=fref, lnzref=lnzref, offref=offref, maxlen=max(ls) if ls else 0)
            log(f"  data n=2^{n.bit_length() - 1} {dist}: S={S} covered={covered} max={max(ls)} flag-segments={len(nz)}")
        del u
        del pre, ones
        log(f"  data n={n} ready in {time.time() - t0:.1f}s")


# ---------------------------------------------------------------------------------------------- crisp

_orig_out = mc._output_count


def crisp_plan(rec, module, n, groups, files, out_count, offs_count, work, tag, iters):
    """A plan whose inputs come from FILES (param name -> path), outputs read back raw."""
    mc._output_count = lambda r, p, c=out_count: c
    try:
        plan = mc.build_plan(rec, n, groups)
    finally:
        mc._output_count = _orig_out
    if offs_count is not None:            # the offsets parameter: S + 1 elements, its descriptor resized
        p = [p for p in rec.params if p.name.upper() == "OFFS"][0]
        b = [b for b in plan["buffers"] if b.name.upper() == "OFFS"][0]
        b.count = offs_count
        base = p.first_slot
        plan["slots"][base + 1] = f"u64 {offs_count * 4}"
        plan["slots"][base + 4] = f"u64 {offs_count}"
        plan["slots"][base + 5] = f"u64 {offs_count}"
    pf = work / f"{rec.name}_{tag}_{groups}.plan"
    mc.write_plan(plan, module, pf, warmup=3, iters=iters)
    byname = {b.bid: b for b in plan["buffers"]}
    lines = pf.read_text(encoding="utf-8").splitlines()
    for i, ln in enumerate(lines):
        if not ln.startswith("buffer "):
            continue
        b = byname[int(ln.split()[1])]
        if b.name.upper() in files:
            assert "init=gen" in ln, ln
            lines[i] = ln.replace("init=gen", f"init=file path={files[b.name.upper()]}")
        elif b.name.upper() == "OUT":
            lines[i] = ln.replace("readback=1", "readback=bin")
    pf.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return pf


def run_crisp(a, plat, data_by_n, work, emit):
    red.FIXTURE_SRC[plat] = HERE / "fixture" / ("seg_fixture_cuda.cpp" if plat == "nvidia" else "seg_fixture_l0.cpp")
    exe = red.build_fixture(work, plat)
    flags = ["--hardware-profile=h100", "--ir-target-arch=sm_90a"] if plat == "nvidia" else ["--hardware-profile=bmg"]
    target = "ptx" if plat == "nvidia" else "spv"
    compiler = red.crisp_compiler_path()
    bad = 0
    for kname, (body, workload) in KERNELS.items():
        if a.kernels and kname not in a.kernels:
            continue
        src = work / f"{kname}.crisp"
        src.write_text(PRELUDE + body.format(L=LOCAL) + "\n", encoding="utf-8")
        module, meta, _ = red.compile_kernel(src, work, compiler, flags, "ieee", "preserve", ir_target=target)
        rec = [r for r in mc.read_metacrisp(meta) if r.name.lower() == kname][0]
        for n, D in data_by_n.items():
            cases = [(None, None)] if workload.startswith("scan") else [(dist, D.seg[dist]) for dist in DISTS]
            for dist, sg in cases:
                if workload == "scan_f32":
                    files, oc, ofc, ref = {"VALS": D.vals_f}, n, None, D.ref["scan_f32"]
                elif workload in ("scan_u32_excl", "scan_lnz_excl", "scan_lnz_rev"):
                    files, oc, ofc, ref = {"VALS": D.vals_u}, n, None, D.ref[workload]
                elif workload == "seg_csr":
                    files, oc, ofc, ref = {"VALS": D.vals_f, "OFFS": sg["offs"]}, sg["S"], sg["S"] + 1, sg["ref"]
                elif workload == "seg_flags_lnz":
                    files, oc, ofc, ref = {"VALS": D.vals_u, "FLAGS": sg["flags"]}, sg["fS"], None, sg["lnzref"]
                elif workload == "seg_flags_offs":
                    files, oc, ofc, ref = {"FLAGS": sg["flags"]}, sg["fS"] + 1, None, sg["offref"]
                else:
                    files, oc, ofc, ref = {"VALS": D.vals_f, "FLAGS": sg["flags"]}, sg["fS"], None, sg["fref"]
                tag = f"n{n.bit_length() - 1}_{dist or 'x'}"
                best = None
                for g in a.groups:
                    pf = crisp_plan(rec, module, n, g, files, oc, ofc, work, tag, a.iters)
                    rf = work / f"{kname}_{tag}_{g}.res"
                    r = subprocess.run([str(exe), str(pf), str(rf)], capture_output=True, text=True, timeout=1800)
                    if r.returncode != 0:
                        bad += 1
                        log(f"  crisp {kname} {tag} g={g}: FIXTURE rc={r.returncode} {(r.stderr or '')[-300:]}")
                        continue
                    us, ok, notes, cnt = None, True, [], {}
                    for ln in rf.read_text().splitlines():
                        t = ln.split()
                        if not t:
                            continue
                        if t[0] == "time_us":
                            us = statistics.median(float(x) for x in t[1:])
                        elif t[0] == "outbin":
                            got = Path(t[4]).read_bytes()
                            if got != ref:
                                ok = False
                                notes.append(f"{t[1]} mismatch (len {len(got)} vs {len(ref)})")
                                if a.keep_bad:
                                    Path(t[4] + ".ref").write_bytes(ref)
                                    continue
                            os.remove(t[4])
                        elif t[0] == "out" and t[2].upper() == "CNT":
                            cnt[t[1]] = int(float(t[4]))
                    if workload.startswith("seg_flags"):
                        for k, v in cnt.items():
                            if v != sg["fS"]:
                                ok = False
                                notes.append(f"count {k}={v} want {sg['fS']}")
                    bad += not ok
                    log(f"  crisp {kname} {tag} g={g}: {'ok' if ok else 'BAD ' + '; '.join(notes)} median {us:.2f} us")
                    rec_ = dict(contender="crisp", variant=kname, workload=workload, dist=dist, log2n=n.bit_length() - 1,
                                groups=g, local=LOCAL, us=us, ok=ok)
                    emit(rec_)
                    if ok and (best is None or us < best["us"]):
                        best = rec_
    return bad


# ------------------------------------------------------------------------------------------------ cub

def run_cub(a, data_by_n, work, emit):
    exe = work / "scan_cub"
    r = subprocess.run(["nvcc", "-O3", "-std=c++17", "-arch=native", str(HERE / "cub" / "scan_cub.cu"), "-o", str(exe)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        log("  CUB build failed:", (r.stderr or "")[-1500:])
        return 1
    bad = 0
    for n, D in data_by_n.items():
        jobs = [("scan_f32", None, [str(D.vals_f)], D.ref["scan_f32"]),
                ("scan_u32_excl", None, [str(D.vals_u)], D.ref["scan_u32_excl"])]
        for dist in DISTS:
            sg = D.seg[dist]
            jobs.append(("seg_csr", dist, [str(D.vals_f), str(sg["offs"]), str(sg["S"])], sg["ref"]))
            jobs.append(("seg_flags", dist, [str(D.vals_f), str(sg["keys"])], sg["fref"]))
        for workload, dist, args, ref in jobs:
            outp = work / "cub_out.bin"
            r = subprocess.run([str(exe), workload, str(n), *args, str(outp), str(a.iters)], capture_output=True,
                               text=True, timeout=900)
            if r.returncode != 0:
                bad += 1
                log(f"  cub {workload} {dist}: rc={r.returncode} {(r.stderr or '')[-300:]}")
                continue
            res = json.loads(r.stdout.strip().splitlines()[-1])
            ok = outp.read_bytes() == ref
            bad += not ok
            log(f"  cub {workload} {dist} n=2^{n.bit_length() - 1}: {'ok' if ok else 'BAD'} median {res['us']:.2f} us")
            emit(dict(contender="cub", variant=res.get("api", workload), workload=workload, dist=dist,
                      log2n=n.bit_length() - 1, us=res["us"], ok=ok))
    return bad


# ---------------------------------------------------------------------------------------------- torch

def run_torch(a, data_by_n, emit):
    import torch
    try:
        import torch_scatter
    except Exception as e:                              # noqa: BLE001
        torch_scatter = None
        log("  torch_scatter not available:", e)
    dev = torch.device("cuda")
    bad = 0

    def timed(fn):
        for _ in range(3):
            fn()
        torch.cuda.synchronize()
        ts = []
        for _ in range(a.iters):
            e0, e1 = torch.cuda.Event(enable_timing=True), torch.cuda.Event(enable_timing=True)
            e0.record(); out = fn(); e1.record(); e1.synchronize()
            ts.append(e0.elapsed_time(e1) * 1000.0)
        return statistics.median(ts), out

    def load(p, dt):
        import numpy as np
        return torch.from_numpy(np.fromfile(p, dtype=dt)).to(dev)

    for n, D in data_by_n.items():
        L = n.bit_length() - 1
        xf, xu = load(D.vals_f, "float32"), load(D.vals_u, "int32")
        jobs = [("scan_f32", None, "torch.cumsum", lambda: torch.cumsum(xf, 0), D.ref["scan_f32"]),
                ("scan_u32_excl", None, "torch.cumsum-x", lambda: torch.cumsum(xu, 0, dtype=torch.int32) - xu,
                 D.ref["scan_u32_excl"])]
        for dist in DISTS:
            sg = D.seg[dist]
            offs = load(sg["offs"], "uint32").to(torch.int64)
            keys = load(sg["keys"], "uint32").to(torch.int64)
            S, fS = sg["S"], sg["fS"]
            xs = xf[: sg["covered"]]
            jobs.append(("seg_csr", dist, "torch.segment_reduce",
                         lambda xs=xs, offs=offs: torch.segment_reduce(xs, "sum", offsets=offs, axis=0), sg["ref"]))
            jobs.append(("seg_flags", dist, "torch.index_add_",
                         lambda keys=keys, fS=fS: torch.zeros(fS, device=dev).index_add_(0, keys, xf), sg["fref"]))
            if torch_scatter is not None:
                jobs.append(("seg_csr", dist, "torch_scatter.segment_csr",
                             lambda xs=xs, offs=offs: torch_scatter.segment_csr(xs, offs, reduce="sum"), sg["ref"]))
                jobs.append(("seg_flags", dist, "torch_scatter.segment_coo",
                             lambda keys=keys, fS=fS: torch_scatter.segment_coo(xf, keys, dim_size=fS, reduce="sum"),
                             sg["fref"]))
        for workload, dist, api, fn, ref in jobs:
            try:
                us, out = timed(fn)
                ok = out.contiguous().cpu().numpy().tobytes() == ref
            except Exception as e:                      # noqa: BLE001
                log(f"  torch {api} {workload} {dist}: ERROR {e}")
                bad += 1
                continue
            bad += not ok
            log(f"  torch {api} {workload} {dist} n=2^{L}: {'ok' if ok else 'BAD'} median {us:.2f} us")
            emit(dict(contender="torch", variant=api, workload=workload, dist=dist, log2n=L, us=us, ok=ok))
    return bad


# --------------------------------------------------------------------------------------------- report

def summary(rows, out: Path, device: str):
    """Best Crisp (with its variant and group count) against every contender, per workload x dist x N."""
    keyf = lambda r: (r["log2n"], r["workload"], r["dist"] or "")
    lines = [f"# Scan / segmented-reduction benchmark -- {device}", "",
             "Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,",
             "named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.", ""]
    for L in sorted({r["log2n"] for r in rows}):
        lines += [f"## N = 2^{L}", "", "| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |",
                  "|---|---|---|---|---|---|---|"]
        groups = {}
        for r in rows:
            if r["log2n"] == L and r["ok"]:
                groups.setdefault(keyf(r), []).append(r)
        for k in sorted(groups, key=lambda k: (k[1], k[2])):
            rs = groups[k]
            cr = [r for r in rs if r["contender"] == "crisp"]
            best = min(cr, key=lambda r: r["us"]) if cr else None
            auto = [r for r in cr if r["variant"] in ("seg_auto", "flags", "scan_f", "scan_ux")]
            autob = min(auto, key=lambda r: r["us"]) if auto else None

            def cell(c, pref=None):
                xs = [r for r in rs if r["contender"] == c and (pref is None or r["variant"].startswith(pref))]
                if not xs:
                    return "n/a"
                b = min(xs, key=lambda r: r["us"])
                return f"{b['us']:.1f}"
            bs = "%.1f (%s@%s)" % (best["us"], best["variant"], best["groups"]) if best else "n/a"
            au = "%.1f" % autob["us"] if autob else "n/a"
            lines.append("| %s | %s | %s | %s | %s | %s | %s |" % (k[1], k[2] or "-", bs, au, cell("cub"),
                                                                 cell("torch", "torch."), cell("torch", "torch_scatter")))
        lines.append("")
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--platform", choices=["intel", "nvidia"], required=True)
    ap.add_argument("--log2n", default="20,24", help="comma list of log2 sizes; =N for a literal size (=1000003)")
    ap.add_argument("--dists", default=None, help="segment distributions (comma list; any uniformK works)")
    ap.add_argument("--keep-bad", action="store_true", help="keep a wrong output (and write .ref beside it)")
    ap.add_argument("--kernels", default=None, help="Crisp kernels to run (comma list of KERNELS names)")
    ap.add_argument("--groups", default=None, help="Crisp group counts to sweep (comma list)")
    ap.add_argument("--iters", type=int, default=20)
    ap.add_argument("--contenders", default=None)
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    a.kernels = a.kernels.split(",") if a.kernels else None
    if a.dists:
        DISTS[:] = a.dists.split(",")
    a.groups = [int(x) for x in (a.groups or ("132,264,528,1056,2112" if a.platform == "nvidia"
                                              else "64,128,256,512,1024")).split(",")]
    cont = (a.contenders or ("crisp,cub,torch" if a.platform == "nvidia" else "crisp")).split(",")
    out = Path(a.out or (HERE / "out" / a.platform))
    work = out / "work"
    work.mkdir(parents=True, exist_ok=True)
    rows = []
    jf = open(out / "results.jsonl", "a", encoding="utf-8")

    def emit(r):
        r["time"] = int(time.time())
        rows.append(r)
        jf.write(json.dumps(r) + "\n"); jf.flush()

    data = {}
    for L in a.log2n.split(","):
        n = int(L[1:]) if L.startswith("=") else 1 << int(L)
        data[n] = Data(n, work / f"data_{L.lstrip('=')}")
    bad = 0
    if "crisp" in cont:
        bad += run_crisp(a, a.platform, data, work, emit)
    if "cub" in cont:
        bad += run_cub(a, data, work, emit)
    if "torch" in cont:
        bad += run_torch(a, data, emit)
    device = a.platform
    summary(rows, out / "summary.md", device)
    log(f"BAD: {bad}")
    log(f"summary: {out / 'summary.md'}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
